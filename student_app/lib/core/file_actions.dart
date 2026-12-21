import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'cloudinary_service.dart';
import 'theme.dart';

/// Opening, previewing and downloading shared files (chat attachments and
/// notes). One implementation for the whole app, with safety checks:
///
/// * only files hosted on this app's Cloudinary account are downloaded or
///   opened automatically — anything else goes through the browser after a
///   warning, so a crafted chat message can't make the phone download and
///   open an arbitrary file;
/// * installable / executable files (apk, exe, sh…) are never opened;
/// * file names coming from other users are sanitised before touching disk.

const Set<String> _imageExts = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif'};

const Set<String> blockedFileExtensions = {
  'apk', 'xapk', 'aab', 'ipa', 'exe', 'msi', 'bat', 'cmd', 'com', 'scr', 'ps1', 'vbs',
  'js', 'jar', 'sh', 'bin', 'elf', 'dmg', 'pkg', 'app', 'deb', 'rpm', 'run', 'lnk',
};

/// True for https URLs on Cloudinary under this app's cloud name.
bool isTrustedMediaUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  if (host != 'res.cloudinary.com') return false;
  return uri.pathSegments.isNotEmpty && uri.pathSegments.first == CloudinaryService.cloudName;
}

String _forceHttps(String url) => url.replaceFirst(RegExp(r'^http://'), 'https://');

/// Removes path separators and odd characters so a name can't escape the
/// download folder (e.g. "../../x") and stays a sensible length.
String sanitizeFileName(String name, {String fallback = 'file'}) {
  var clean = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
      .replaceAll(RegExp(r'\.{2,}'), '.')
      .trim();
  if (clean.startsWith('.')) clean = clean.substring(1);
  if (clean.isEmpty) clean = fallback;
  if (clean.length > 120) clean = clean.substring(clean.length - 120);
  return clean;
}

/// File extension from the URL fragment (#ext=pdf), query, file name or path.
String extFromUrl(String url, String fileName) {
  final uri = Uri.tryParse(url);
  if (uri != null) {
    final frag = uri.fragment;
    if (frag.startsWith('ext=')) return frag.substring(4).toLowerCase();
    if (frag.isNotEmpty && !frag.contains('=') && frag.length <= 5) return frag.toLowerCase();
    final extParam = uri.queryParameters['ext'];
    if (extParam != null && extParam.isNotEmpty) return extParam.toLowerCase();
  }
  final nameParts = fileName.split('.');
  if (nameParts.length > 1) {
    final possible = nameParts.last.toLowerCase().split('?').first;
    if (possible.length >= 2 && possible.length <= 5) return possible;
  }
  if (uri != null) {
    final segment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    final parts = segment.split('.');
    if (parts.length > 1) return parts.last.toLowerCase();
  }
  return 'bin';
}

String _realFileName(String url, String displayName) {
  final uri = Uri.tryParse(url);
  final fromUrl = (uri == null || uri.pathSegments.isEmpty) ? '' : uri.pathSegments.last;
  final ext = extFromUrl(url, fromUrl.isNotEmpty ? fromUrl : displayName);
  final base = sanitizeFileName(displayName.isNotEmpty ? displayName : fromUrl);
  return base.toLowerCase().endsWith('.$ext') ? base : '$base.$ext';
}

Future<http.Response> _fetch(String url) async {
  final response = await http.get(Uri.parse(url).removeFragment()).timeout(const Duration(minutes: 2));
  if (response.statusCode == 401 && url.contains('cloudinary.com')) {
    throw Exception('Cloudinary blocked this file (401). In the Cloudinary console, allow PDF/ZIP delivery '
        'under Settings → Security → Restricted media types.');
  }
  if (response.statusCode != 200) throw Exception('Download failed (${response.statusCode})');
  return response;
}

Future<bool> _confirmExternal(BuildContext context, String url) async {
  final host = Uri.tryParse(url)?.host ?? url;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dCtx) => PremiumDialog(
      title: 'Open external link?',
      icon: Icons.open_in_new_rounded,
      content: Text(
        'This file is hosted on $host, outside Meetra. Only open it if you trust the sender.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.textMuted),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
        const SizedBox(width: 8),
        ElevatedButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('Open')),
      ],
    ),
  );
  return ok == true;
}

Future<void> _launchExternal(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    showMeetraSnack(context, 'This link cannot be opened.', type: SnackType.error);
    return;
  }
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
    showMeetraSnack(context, 'No app found to open this link.', type: SnackType.error);
  }
}

/// Previews a file: images open in-app, other files download to a temp
/// folder and open with the system viewer.
Future<void> openFileUrl(BuildContext context, String rawUrl, String fileName) async {
  final url = _forceHttps(rawUrl);
  final ext = extFromUrl(url, fileName);

  if (blockedFileExtensions.contains(ext)) {
    showMeetraSnack(context, 'For your safety, .$ext files cannot be opened in Meetra.', type: SnackType.error);
    return;
  }

  if (!isTrustedMediaUrl(url)) {
    if (await _confirmExternal(context, url) && context.mounted) await _launchExternal(context, url);
    return;
  }

  if (_imageExts.contains(ext)) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => FullScreenImageViewer(imageUrl: url, title: fileName)));
    return;
  }

  if (kIsWeb) {
    await _launchExternal(context, url);
    return;
  }

  showMeetraSnack(context, 'Opening file…');
  try {
    final response = await _fetch(url);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_realFileName(url, fileName)}');
    await file.writeAsBytes(response.bodyBytes);
    if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();

    final result = await OpenFilex.open(file.path);
    if (result.type != ResultType.done && context.mounted) {
      final openInBrowser = await showDialog<bool>(
        context: context,
        builder: (dCtx) => PremiumDialog(
          title: 'No app for .$ext files',
          icon: Icons.help_outline_rounded,
          content: const Text('Open it in your browser instead?', textAlign: TextAlign.center),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
            const SizedBox(width: 8),
            ElevatedButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('Open browser')),
          ],
        ),
      );
      if (openInBrowser == true && context.mounted) await _launchExternal(context, url);
    }
  } catch (e) {
    if (context.mounted) {
      showMeetraSnack(context, 'Could not open file: ${e.toString().replaceFirst('Exception: ', '')}',
          type: SnackType.error);
    }
  }
}

Future<Directory> _downloadsDirectory() async {
  Directory? dir;
  try {
    if (Platform.isAndroid) {
      dir = await getDownloadsDirectory();
      dir ??= await getExternalStorageDirectory();
    } else if (Platform.isIOS) {
      dir = await getApplicationDocumentsDirectory();
    } else {
      dir = await getDownloadsDirectory();
    }
  } catch (e) {
    debugPrint('Error getting downloads directory: $e');
  }
  return dir ?? await getApplicationDocumentsDirectory();
}

Future<String> _uniquePath(Directory directory, String fileName) async {
  final dot = fileName.lastIndexOf('.');
  final base = dot > 0 ? fileName.substring(0, dot) : fileName;
  final ext = dot > 0 ? fileName.substring(dot) : '';
  var path = '${directory.path}/$fileName';
  var counter = 1;
  while (await File(path).exists()) {
    path = '${directory.path}/$base ($counter)$ext';
    counter++;
  }
  return path;
}

/// Saves a permanent copy of a file to the device's downloads folder.
Future<void> downloadFileToDevice(BuildContext context, String rawUrl, String fileName) async {
  final url = _forceHttps(rawUrl);
  final ext = extFromUrl(url, fileName);
  if (blockedFileExtensions.contains(ext)) {
    showMeetraSnack(context, 'For your safety, .$ext files cannot be downloaded.', type: SnackType.error);
    return;
  }
  if (!isTrustedMediaUrl(url) || kIsWeb) {
    if (kIsWeb || await _confirmExternal(context, url)) {
      if (context.mounted) await _launchExternal(context, url);
    }
    return;
  }

  showMeetraSnack(context, 'Downloading…');
  try {
    final response = await _fetch(url);
    final dir = await _downloadsDirectory();
    final path = await _uniquePath(dir, _realFileName(url, fileName));
    await File(path).writeAsBytes(response.bodyBytes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final open = await showDialog<bool>(
      context: context,
      builder: (dCtx) => PremiumDialog(
        title: 'Download complete',
        icon: Icons.download_done_rounded,
        content: Text('Saved as ${path.split('/').last}', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Close')),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('Open')),
        ],
      ),
    );
    if (open == true) {
      final result = await OpenFilex.open(path);
      if (result.type != ResultType.done && context.mounted) {
        showMeetraSnack(context, 'Cannot open file: ${result.message}', type: SnackType.warning);
      }
    }
  } catch (e) {
    if (context.mounted) {
      showMeetraSnack(context, 'Download failed: ${e.toString().replaceFirst('Exception: ', '')}',
          type: SnackType.error);
    }
  }
}

/// Tap on an attachment: images open straight in the viewer, other files
/// show the open / download sheet.
void openFilePreview(BuildContext context, String rawUrl, String fileName) {
  final url = _forceHttps(rawUrl);
  final ext = extFromUrl(url, fileName);
  if (_imageExts.contains(ext) && isTrustedMediaUrl(url)) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => FullScreenImageViewer(imageUrl: url, title: fileName)));
    return;
  }
  showFileOptionsSheet(context, url, fileName);
}

/// Bottom sheet with "Preview / open" and "Download" for a file.
Future<void> showFileOptionsSheet(BuildContext context, String fileUrl, String fileName) {
  final ext = extFromUrl(fileUrl, fileName).toUpperCase();
  return showGlassSheet<void>(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const GlowIconBadge(icon: Icons.description_rounded, size: 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(fileName, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text('$ext file', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.visibility_rounded, color: AppTheme.secondaryTeal),
            title: const Text('Preview / open'),
            subtitle: const Text('Open with an app on your device'),
            onTap: () {
              Navigator.pop(ctx);
              openFileUrl(context, fileUrl, fileName);
            },
          ),
          ListTile(
            leading: const Icon(Icons.download_rounded, color: AppTheme.accentNeon),
            title: const Text('Download'),
            subtitle: const Text('Save a copy to your device'),
            onTap: () {
              Navigator.pop(ctx);
              downloadFileToDevice(context, fileUrl, fileName);
            },
          ),
        ],
      ),
    ),
  );
}

/// Zoomable full-screen image viewer.
class FullScreenImageViewer extends StatelessWidget {
  final String imageUrl;
  final String title;

  const FullScreenImageViewer({super.key, required this.imageUrl, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Download',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => downloadFileToDevice(context, imageUrl, title),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Hero(
            tag: imageUrl,
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const MeetraLoader(size: 48),
              errorBuilder: (context, error, stackTrace) => const Text(
                'Failed to load image',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
