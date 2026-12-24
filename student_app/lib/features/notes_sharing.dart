import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import '../core/cloudinary_service.dart';
import '../core/file_actions.dart';

// ─────────────────────────────────────────────
// MAIN WIDGET
// ─────────────────────────────────────────────
class NotesSharingTab extends ConsumerStatefulWidget {
  const NotesSharingTab({super.key});

  @override
  ConsumerState<NotesSharingTab> createState() => _NotesSharingTabState();
}

class _NotesSharingTabState extends ConsumerState<NotesSharingTab> {
  final _searchController = TextEditingController();
  List<NoteModel> _notes = [];
  bool _isLoading = false;
  bool _isUploading = false;
  double _uploadProgress = 0;
  String _selectedSemester = 'Semester 1';

  String? _selectedSubject;

  final List<String> _semesters = [
    'Semester 1',
    'Semester 2',
    'Semester 3',
    'Semester 4',
    'Semester 5',
    'Semester 6',
    'Semester 7',
    'Semester 8',
  ];

  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    final mySemester = ref.read(currentUserProvider)?.semester ?? '';
    if (_semesters.contains(mySemester)) _selectedSemester = mySemester;
    _loadNotes();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNotes() async {
    setState(() => _isLoading = true);
    try {
      final results = await ref.read(noteRepositoryProvider).getNotes(
            semester: _selectedSemester,
            query: _searchController.text.trim().isEmpty
                ? null
                : _searchController.text.trim(),
          );
      if (mounted) setState(() => _notes = results);
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Failed to load notes: $e', type: SnackType.error);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Map<String, int> get _subjectFolders {
    final map = <String, int>{};
    for (final n in _notes) {
      if (n.subject.isNotEmpty) {
        map[n.subject] = (map[n.subject] ?? 0) + 1;
      }
    }
    return map;
  }

  List<NoteModel> get _notesInSelectedSubject {
    if (_selectedSubject == null) return [];
    return _notes
        .where((n) =>
            n.subject.toLowerCase() == _selectedSubject!.toLowerCase())
        .toList();
  }

  Future<void> _pickAndUploadNote() async {
    final result =
        await FilePicker.platform.pickFiles(type: FileType.any, withData: kIsWeb);
    if (result == null || result.files.isEmpty) return;
    if (!mounted) return;

    final pickedFile = result.files.first;
    final fileName = pickedFile.name;
    final sizeInBytes = pickedFile.size;
    final sizeInMB = sizeInBytes / (1024 * 1024);
    final sizeString = sizeInMB >= 1.0
        ? '${sizeInMB.toStringAsFixed(1)} MB'
        : '${(sizeInBytes / 1024).toStringAsFixed(0)} KB';

    final titleCtrl = TextEditingController(
        text: fileName.replaceAll(RegExp(r'\.[^.]+$'), ''));
    final subjectCtrl =
        TextEditingController(text: _selectedSubject ?? '');
    final teacherCtrl = TextEditingController();
    String chosenSemester = _selectedSemester;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => PremiumDialog(
        title: 'Upload Note',
        icon: Icons.upload_file,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.insert_drive_file, color: Colors.redAccent, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$fileName ($sizeString)',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (sizeInMB > 15.0) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 16),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Large file. Upload may take a while.',
                      style: TextStyle(fontSize: 11, color: Colors.orange.shade300),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            _glassField(titleCtrl, 'Note Title'),
            const SizedBox(height: 12),
            _glassField(subjectCtrl, 'Subject Name (e.g. Physics)'),
            const SizedBox(height: 12),
            StatefulBuilder(
              builder: (ctx, setInner) => Theme(
                data: Theme.of(ctx).copyWith(canvasColor: const Color(0xFF1E293B)),
                child: DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'Semester'),
                  dropdownColor: AppTheme.surface,
                  initialValue: chosenSemester,
                  items: _semesters
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setInner(() => chosenSemester = val);
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            _glassField(teacherCtrl, 'Teacher Name *'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onPressed: () {
              if (titleCtrl.text.trim().isNotEmpty &&
                  subjectCtrl.text.trim().isNotEmpty &&
                  teacherCtrl.text.trim().isNotEmpty) {
                Navigator.pop(ctx, true);
              } else {
                showMeetraSnack(context, 'Please fill in title, subject and teacher.', type: SnackType.warning);
              }
            },
            child: const Text('Upload', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      titleCtrl.dispose();
      subjectCtrl.dispose();
      teacherCtrl.dispose();
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0;
    });

    try {
      String downloadUrl;
      if (kIsWeb) {
        final bytes = pickedFile.bytes!;
        downloadUrl = await CloudinaryService.uploadFile(
          bytes,
          fileName,
          onProgress: (progress) {
            if (mounted) {
              setState(() => _uploadProgress = progress);
            }
          },
        );
      } else {
        final file = File(pickedFile.path!);
        downloadUrl = await CloudinaryService.uploadFile(
          file,
          fileName,
          onProgress: (progress) {
            if (mounted) {
              setState(() => _uploadProgress = progress);
            }
          },
        );
      }

      final ext = fileName.split('.').last.toLowerCase();
      downloadUrl = '$downloadUrl#ext=$ext';

      final currentUser = ref.read(currentUserProvider);
      final currentUserId = currentUser?.id ?? '';
      final currentUserName = currentUser?.name.isNotEmpty == true
          ? currentUser!.name
          : (currentUser?.email.split('@').first ?? 'Unknown');

      final note = NoteModel(
        id: '',
        uploadedBy: currentUserId,
        uploaderName: currentUserName,
        title: titleCtrl.text.trim(),
        fileUrl: downloadUrl,
        subject: subjectCtrl.text.trim(),
        semester: chosenSemester,
        teacher: teacherCtrl.text.trim(),
        groupId: '',
        uploadedAt: DateTime.now(),
      );

      await ref.read(noteRepositoryProvider).uploadNote(note);

      if (mounted) {
        showMeetraSnack(context, 'Note uploaded!', type: SnackType.success);
        setState(() {
          _uploadProgress = 1.0;
          _selectedSemester = chosenSemester;
          _selectedSubject = subjectCtrl.text.trim();
        });
        _loadNotes();
      }
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Upload failed: $e', type: SnackType.error);
    } finally {
      titleCtrl.dispose();
      subjectCtrl.dispose();
      teacherCtrl.dispose();
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _showNoteOptions(NoteModel note) {
    final currentUserId = ref.read(currentUserIdProvider);
    final isOwner = note.uploadedBy == currentUserId;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ClipRRect(
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            decoration: BoxDecoration(
              color:
                  const Color(0xFF1E293B).withValues(alpha: 0.92),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 1),
            ),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  note.title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${note.subject} · ${note.semester}',
                  style: const TextStyle(
                      color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 20),
                _optionTile(
                  icon: Icons.link,
                  iconColor: AppTheme.primaryBlue,
                  label: 'Copy Secure Link',
                  subtitle: 'Share the file URL with others',
                  onTap: () {
                    final httpsUrl = note.fileUrl
                        .replaceFirst(RegExp(r'^http://'), 'https://');
                    Clipboard.setData(ClipboardData(text: httpsUrl));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Link copied to clipboard!')),
                    );
                  },
                ),
                if (isOwner) ...[
                  const Divider(color: Colors.white12, height: 24),
                  _optionTile(
                    icon: Icons.delete_outline,
                    iconColor: Colors.redAccent,
                    label: 'Delete Note',
                    subtitle: 'Permanently remove this note',
                    onTap: () async {
                      Navigator.pop(ctx);
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          backgroundColor: const Color(0xFF1E293B),
                          title: const Text('Delete Note',
                              style: TextStyle(color: Colors.white)),
                          content: const Text(
                            'Are you sure you want to delete this note? This cannot be undone.',
                            style: TextStyle(color: Colors.white70),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dCtx, false),
                              child: const Text('Cancel',
                                  style:
                                      TextStyle(color: Colors.white70)),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.redAccent),
                              onPressed: () =>
                                  Navigator.pop(dCtx, true),
                              child: const Text('Delete',
                                  style:
                                      TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        try {
                          await ref
                              .read(noteRepositoryProvider)
                              .deleteNote(note.id);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Note deleted.'),
                                  backgroundColor: Colors.orange),
                            );
                            _loadNotes();
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Delete failed: $e')),
                            );
                          }
                        }
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassField(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        enabledBorder: OutlineInputBorder(
          borderSide:
              BorderSide(color: Colors.white.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide:
              const BorderSide(color: AppTheme.primaryBlue),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _optionTile({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14)),
                  Text(subtitle,
                      style: const TextStyle(
                          color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white24),
          ],
        ),
      ),
    );
  }

  IconData _iconForExt(String ext) {
    if (ext == 'pdf') return Icons.picture_as_pdf;
    if (['doc', 'docx'].contains(ext)) return Icons.description;
    if (['ppt', 'pptx'].contains(ext)) return Icons.slideshow;
    if (['xls', 'xlsx'].contains(ext)) return Icons.table_chart;
    if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)) return Icons.image;
    if (['mp4', 'mov', 'avi', 'mkv'].contains(ext)) return Icons.videocam;
    if (['mp3', 'wav', 'aac'].contains(ext)) return Icons.audiotrack;
    if (['zip', 'rar', '7z'].contains(ext)) return Icons.folder_zip;
    return Icons.insert_drive_file;
  }

  Color _colorForExt(String ext) {
    if (ext == 'pdf') return Colors.redAccent;
    if (['doc', 'docx'].contains(ext)) return const Color(0xFF2B7CF4);
    if (['ppt', 'pptx'].contains(ext)) return Colors.deepOrange;
    if (['xls', 'xlsx'].contains(ext)) return Colors.green;
    if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)) return Colors.purple;
    if (['mp4', 'mov', 'avi', 'mkv'].contains(ext)) return Colors.teal;
    return Colors.blueGrey;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_notes',
        onPressed: _isUploading ? null : _pickAndUploadNote,
        icon: _isUploading ? const MeetraLoader.small() : const Icon(Icons.upload_file_rounded),
        label: Text(
          _isUploading ? '${(_uploadProgress * 100).round()}%' : 'Upload note',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          if (_isUploading)
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Uploading… ${(_uploadProgress * 100).round()}%',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: _uploadProgress),
                      duration: AppTheme.medium,
                      builder: (context, v, _) => LinearProgressIndicator(value: v, minHeight: 6),
                    ),
                  ),
                ],
              ),
            ),

          SizedBox(
            height: 44,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _semesters.length,
              itemBuilder: (context, idx) {
                final sem = _semesters[idx];
                final isSelected = _selectedSemester == sem;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(sem.replaceFirst('Semester ', 'Sem ')),
                    selected: isSelected,
                    showCheckmark: false,
                    selectedColor: AppTheme.primaryBlue.withValues(alpha: 0.45),
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : AppTheme.textMuted,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _selectedSemester = sem;
                        _selectedSubject = null;
                      });
                      _loadNotes();
                    },
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: AnimatedSwitcher(
              duration: AppTheme.medium,
              child: _isLoading
                  ? const SkeletonList(key: ValueKey('loading'), count: 4)
                  : KeyedSubtree(
                      key: ValueKey('${_selectedSemester}_${_selectedSubject ?? ''}'),
                      child: _selectedSubject == null ? _buildFolderView() : _buildNotesListView(),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFolderView() {
    final folders = _subjectFolders;

    if (folders.isEmpty) {
      return EmptyState(
        icon: Icons.folder_open_rounded,
        title: 'No notes in $_selectedSemester yet',
        message: 'Tap "Upload note" to share the first one with your classmates.',
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 1.15,
      ),
      itemCount: folders.length,
      itemBuilder: (context, idx) {
        final subject = folders.keys.elementAt(idx);
        final count = folders[subject]!;
        return FadeSlideIn.staggered(
          index: idx,
          child: GlassCard(
            padding: const EdgeInsets.all(18),
            onTap: () => setState(() => _selectedSubject = subject),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: AppTheme.brandGradient,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(color: AppTheme.primaryBlue.withValues(alpha: 0.4), blurRadius: 14, spreadRadius: -4),
                    ],
                  ),
                  child: const Icon(Icons.folder_rounded, color: Colors.white, size: 28),
                ),
                const Spacer(),
                Text(
                  subject,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.white),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$count ${count == 1 ? "note" : "notes"}',
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.secondaryTeal),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNotesListView() {
    final notes = _notesInSelectedSubject;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
          child: Row(
            children: [
              IconButton(
                icon:
                    const Icon(Icons.arrow_back_ios_new, size: 18),
                onPressed: () =>
                    setState(() => _selectedSubject = null),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedSubject!,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: Colors.white),
                    ),
                    Text(
                      '$_selectedSemester · ${notes.length} ${notes.length == 1 ? "note" : "notes"}',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white54),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search in $_selectedSubject…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _loadNotes);
            },
          ),
        ),

        if (notes.isEmpty)
          const Expanded(
            child: EmptyState(icon: Icons.search_off_rounded, title: 'No notes found'),
          )
        else
          Expanded(
            child: ListView.builder(
              itemCount: notes.length,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              itemBuilder: (context, idx) {
                final note = notes[idx];

                // FIX: Extract extension from the actual URL filename, not note.title.
                // note.title is a display name like "Physics Chapter 3" with no extension.
                // Using it caused _extFromUrl to always return 'bin', making all files
                // fail to open because OpenFilex couldn't determine the MIME type.
                final urlFileName =
                    Uri.parse(note.fileUrl).path.split('/').last;
                final fileExt = extFromUrl(
                    note.fileUrl,
                    urlFileName.isNotEmpty ? urlFileName : note.title);

                final displayName = note.uploaderName.isNotEmpty
                    ? note.uploaderName
                    : (note.uploadedBy.length > 8
                        ? '${note.uploadedBy.substring(0, 8)}...'
                        : note.uploadedBy);

                return FadeSlideIn.staggered(
                  key: ValueKey(note.id),
                  index: idx,
                  child: Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: GestureDetector(
                    onTap: () {
                      // FIX: Pass the real URL filename so the file dialog
                      // and download use the correct extension.
                      final displayFileName = '${note.title}.$fileExt';
                      showFileOptionsSheet(
                          context, note.fileUrl, displayFileName);
                    },
                    onLongPress: () => _showNoteOptions(note),
                    child: GlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: _colorForExt(fileExt)
                                  .withValues(alpha: 0.15),
                              borderRadius:
                                  BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _iconForExt(fileExt),
                              color: _colorForExt(fileExt),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  note.title,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Teacher: ${note.teacher}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.white60),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'By: $displayName',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.white38),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.open_in_new,
                                color: AppTheme.primaryBlue,
                                size: 20),
                            tooltip: 'Open',
                            onPressed: () {
                              final displayFileName = '${note.title}.$fileExt';
                              showFileOptionsSheet(context,
                                  note.fileUrl, displayFileName);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}