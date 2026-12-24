import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import '../core/cloudinary_service.dart';
import 'chat_screen.dart';

const _semesterOptions = [
  'Semester 1', 'Semester 2', 'Semester 3', 'Semester 4',
  'Semester 5', 'Semester 6', 'Semester 7', 'Semester 8',
];

class ProfileScreen extends ConsumerStatefulWidget {
  final UserModel user;
  final bool isOwnProfile;

  const ProfileScreen({super.key, required this.user, this.isOwnProfile = true});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _universityController;
  late final TextEditingController _goalsController;
  late String _semester;
  late List<String> _subjects;

  bool _isEditing = false;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  String _profileImageUrl = '';

  // Availability schedule state
  final Map<String, bool> _selectedDays = {
    'Mon': false, 'Tue': false, 'Wed': false,
    'Thu': false, 'Fri': false, 'Sat': false, 'Sun': false,
  };
  TimeOfDay _fromTime = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _toTime = const TimeOfDay(hour: 14, minute: 0);

  @override
  void initState() {
    super.initState();
    final u = widget.isOwnProfile ? (ref.read(currentUserProvider) ?? widget.user) : widget.user;
    _nameController = TextEditingController(text: u.name);
    _universityController = TextEditingController(text: u.university);
    _goalsController = TextEditingController(text: u.studyGoals);
    _semester = u.semester;
    _subjects = List<String>.from(u.subjects);
    _profileImageUrl = u.profileImage;
    _parseAvailability(u.availability);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _universityController.dispose();
    _goalsController.dispose();
    super.dispose();
  }

  /// Parses strings like "Mon, Wed, Fri: 10:00 AM – 2:00 PM" (days and times).
  void _parseAvailability(String availability) {
    final colon = availability.indexOf(':');
    if (colon <= 0) return;
    for (final day in availability.substring(0, colon).split(',').map((d) => d.trim())) {
      if (_selectedDays.containsKey(day)) _selectedDays[day] = true;
    }
    final times = RegExp(r'(\d{1,2}):(\d{2})\s*([AaPp][Mm])?').allMatches(availability.substring(colon + 1)).toList();
    TimeOfDay? parse(RegExpMatch m) {
      var h = int.tryParse(m.group(1)!) ?? 0;
      final min = int.tryParse(m.group(2)!) ?? 0;
      final ampm = m.group(3)?.toLowerCase();
      if (ampm == 'pm' && h < 12) h += 12;
      if (ampm == 'am' && h == 12) h = 0;
      if (h > 23 || min > 59) return null;
      return TimeOfDay(hour: h, minute: min);
    }

    if (times.isNotEmpty) _fromTime = parse(times.first) ?? _fromTime;
    if (times.length > 1) _toTime = parse(times[1]) ?? _toTime;
  }

  String _buildAvailabilityString() {
    final days = _selectedDays.entries.where((e) => e.value).map((e) => e.key).toList();
    if (days.isEmpty) return 'Not set';
    return '${days.join(', ')}: ${_fromTime.format(context)} – ${_toTime.format(context)}';
  }

  Future<void> _pickAndUploadPhoto() async {
    final picker = ImagePicker();
    final ImageSource? source = kIsWeb
        ? ImageSource.gallery
        : await showGlassSheet<ImageSource>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.photo_library_rounded, color: AppTheme.secondaryTeal),
                      title: const Text('Choose from gallery'),
                      onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                    ),
                    ListTile(
                      leading: const Icon(Icons.photo_camera_rounded, color: AppTheme.accentNeon),
                      title: const Text('Take a photo'),
                      onTap: () => Navigator.pop(ctx, ImageSource.camera),
                    ),
                  ],
                ),
              ),
            ),
          );
    if (source == null) return;
    final picked = await picker.pickImage(source: source, imageQuality: 75, maxWidth: 800, maxHeight: 800);
    if (picked == null) return;

    setState(() => _isUploadingPhoto = true);
    try {
      final downloadUrl = kIsWeb
          ? await CloudinaryService.uploadImage(await picked.readAsBytes(), picked.name)
          : await CloudinaryService.uploadImage(File(picked.path));
      // Only touch the photo field so unsaved edits elsewhere aren't overwritten.
      await ref.read(userRepositoryProvider).updateUserFields(widget.user.id, {'profileImage': downloadUrl});
      if (!mounted) return;
      setState(() => _profileImageUrl = downloadUrl);
      showMeetraSnack(context, 'Profile picture updated!', type: SnackType.success);
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Photo upload failed: $e', type: SnackType.error);
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<void> _pickTime({required bool from}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: from ? _fromTime : _toTime,
      helpText: from ? 'Available from' : 'Available until',
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _fromTime = picked;
      } else {
        _toTime = picked;
      }
    });
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showMeetraSnack(context, 'Your name cannot be empty.', type: SnackType.warning);
      return;
    }
    setState(() => _isSaving = true);
    final base = ref.read(currentUserProvider) ?? widget.user;
    final updatedUser = base.copyWith(
      name: name,
      university: _universityController.text.trim(),
      semester: _semester,
      studyGoals: _goalsController.text.trim(),
      availability: _buildAvailabilityString(),
      subjects: _subjects,
      profileImage: _profileImageUrl,
    );
    try {
      await ref.read(userRepositoryProvider).updateUser(updatedUser);
      if (!mounted) return;
      setState(() => _isEditing = false);
      showMeetraSnack(context, 'Profile saved!', type: SnackType.success);
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Failed to save profile: $e', type: SnackType.error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => PremiumDialog(
        title: 'Log out?',
        icon: Icons.logout_rounded,
        content: const Text('You can sign back in anytime.', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    await ref.read(authRepositoryProvider).logout();
    navigator.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Other people's profiles stay as passed in; your own follows live edits.
    final user = widget.isOwnProfile ? (ref.watch(currentUserProvider) ?? widget.user) : widget.user;
    final displayName = _isEditing ? _nameController.text : user.name;

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: Padding(
            padding: const EdgeInsets.all(6),
            child: GlassIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          title: Text(widget.isOwnProfile ? 'My profile' : 'Profile'),
          actions: [
            if (widget.isOwnProfile)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: GlassIconButton(
                  icon: _isEditing ? Icons.close_rounded : Icons.edit_rounded,
                  tooltip: _isEditing ? 'Cancel editing' : 'Edit profile',
                  onPressed: () => setState(() => _isEditing = !_isEditing),
                ),
              ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          child: Column(
            children: [
              // ── Header ──
              FadeSlideIn(
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    Hero(
                      tag: 'avatar_${user.id}',
                      child: _isUploadingPhoto
                          ? Container(
                              width: 128,
                              height: 128,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.06),
                              ),
                              child: const MeetraLoader(size: 48),
                            )
                          : MeetraAvatar(name: user.name, imageUrl: _profileImageUrl, radius: 60, ring: true),
                    ),
                    AnimatedScale(
                      scale: _isEditing ? 1 : 0,
                      duration: AppTheme.medium,
                      curve: Curves.easeOutBack,
                      child: GestureDetector(
                        onTap: _isUploadingPhoto ? null : _pickAndUploadPhoto,
                        child: const GlowIconBadge(icon: Icons.photo_camera_rounded, size: 42),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FadeSlideIn(
                delay: const Duration(milliseconds: 80),
                child: Column(
                  children: [
                    Text(displayName.isEmpty ? 'Student' : displayName,
                        style: text.headlineSmall, textAlign: TextAlign.center),
                    if (user.university.isNotEmpty || user.semester.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          [user.university, user.semester].where((s) => s.isNotEmpty).join(' · '),
                          style: text.bodyMedium?.copyWith(color: AppTheme.textMuted),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FadeSlideIn(
                delay: const Duration(milliseconds: 140),
                child: Row(
                  children: [
                    Expanded(child: _StatTile(icon: Icons.menu_book_rounded, value: '${_subjects.length}', label: 'Subjects')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        icon: Icons.calendar_month_rounded,
                        value: '${_selectedDays.values.where((v) => v).length}',
                        label: 'Days free',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        icon: Icons.flag_rounded,
                        value: user.studyGoals.isEmpty ? '—' : '✓',
                        label: 'Goals',
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.isOwnProfile) ...[
                const SizedBox(height: 16),
                GradientButton(
                  label: 'Message ${user.name.split(' ').first}',
                  icon: Icons.chat_bubble_rounded,
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(receiverId: user.id, receiverName: user.name, isGroup: false),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),

              // ── Details ──
              FadeSlideIn(
                delay: const Duration(milliseconds: 200),
                child: GlassCard(
                  child: AnimatedSize(
                    duration: AppTheme.medium,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _isEditing ? _buildEditForm(context) : _buildDetails(context, user),
                  ),
                ),
              ),

              if (widget.isOwnProfile) ...[
                const SizedBox(height: 22),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                  onPressed: _logout,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Log out'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(BuildContext context, UserModel user) {
    final text = Theme.of(context).textTheme;
    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: AppTheme.secondaryTeal),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.labelSmall?.copyWith(color: AppTheme.textMuted)),
                    const SizedBox(height: 2),
                    Text(value.isEmpty ? 'Not set' : value, style: text.bodyLarge),
                  ],
                ),
              ),
            ],
          ),
        );

    return Column(
      key: const ValueKey('details'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row(Icons.school_rounded, 'University', user.university),
        row(Icons.layers_rounded, 'Semester', user.semester),
        row(Icons.schedule_rounded, 'Availability', user.availability),
        row(Icons.flag_rounded, 'Study goals', user.studyGoals),
        const SizedBox(height: 8),
        Text('Subjects', style: text.labelSmall?.copyWith(color: AppTheme.textMuted)),
        const SizedBox(height: 8),
        if (user.subjects.isEmpty)
          const Text('No subjects added yet')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: user.subjects.map((s) => TagChip(label: s, color: AppTheme.secondaryTeal)).toList(),
          ),
      ],
    );
  }

  Widget _buildEditForm(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final semesterItems = [
      ..._semesterOptions,
      if (_semester.isNotEmpty && !_semesterOptions.contains(_semester)) _semester,
    ];
    return Column(
      key: const ValueKey('edit'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _nameController,
          maxLength: 50,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Full name',
            prefixIcon: Icon(Icons.person_outline_rounded),
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _universityController,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'University',
            prefixIcon: Icon(Icons.school_outlined),
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),
        // A fixed list keeps semesters consistent so partner filters match.
        DropdownButtonFormField<String>(
          initialValue: _semester.isEmpty ? null : _semester,
          decoration: const InputDecoration(labelText: 'Semester', prefixIcon: Icon(Icons.layers_outlined)),
          items: semesterItems.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
          onChanged: (v) => setState(() => _semester = v ?? ''),
        ),
        const SizedBox(height: 18),
        Text('Availability', style: text.titleSmall),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _selectedDays.keys.map((day) {
            return FilterChip(
              label: Text(day),
              selected: _selectedDays[day]!,
              showCheckmark: false,
              selectedColor: AppTheme.primaryBlue.withValues(alpha: 0.4),
              onSelected: (val) => setState(() => _selectedDays[day] = val),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.wb_sunny_outlined, size: 18),
                label: Text(_fromTime.format(context)),
                onPressed: () => _pickTime(from: true),
              ),
            ),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('to')),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.nightlight_outlined, size: 18),
                label: Text(_toTime.format(context)),
                onPressed: () => _pickTime(from: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _goalsController,
          maxLines: 3,
          maxLength: 300,
          decoration: const InputDecoration(labelText: 'Study goals', prefixIcon: Icon(Icons.flag_outlined)),
        ),
        const SizedBox(height: 10),
        Text('Subjects', style: text.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ..._subjects.map((sub) => InputChip(
                  label: Text(sub),
                  onDeleted: () => setState(() => _subjects.remove(sub)),
                )),
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add subject'),
              onPressed: _showAddSubjectDialog,
            ),
          ],
        ),
        const SizedBox(height: 24),
        GradientButton(label: 'Save changes', icon: Icons.check_rounded, isLoading: _isSaving, onPressed: _saveProfile),
      ],
    );
  }

  void _showAddSubjectDialog() {
    final subCtrl = TextEditingController();
    void add(BuildContext ctx) {
      final value = subCtrl.text.trim();
      final exists = _subjects.any((s) => s.toLowerCase() == value.toLowerCase());
      if (value.isNotEmpty && !exists && value.length <= 40) {
        setState(() => _subjects.add(value));
      }
      Navigator.pop(ctx);
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => PremiumDialog(
        title: 'Add a subject',
        icon: Icons.menu_book_rounded,
        content: TextField(
          controller: subCtrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Linear Algebra'),
          onSubmitted: (_) => add(ctx),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: () => add(ctx), child: const Text('Add')),
        ],
      ),
    ).whenComplete(subCtrl.dispose);
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _StatTile({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      borderRadius: 18,
      child: Column(
        children: [
          Icon(icon, color: AppTheme.secondaryTeal, size: 20),
          const SizedBox(height: 6),
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
        ],
      ),
    );
  }
}
