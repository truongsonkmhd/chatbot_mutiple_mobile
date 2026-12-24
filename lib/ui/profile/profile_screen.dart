import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/profile_strings.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/failure.dart';
import '../../models/user.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/image_library.dart';
import '../../repositories/profile_repository.dart';
import '../common/failure_text.dart';
import '../common/section_card.dart';
import '../common/section_views.dart';
import 'password_screen.dart';
import 'user_avatar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.auth,
    required this.profile,
    required this.images,
  });

  final AuthRepository auth;
  final ProfileRepository profile;
  final ImageLibrary images;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

enum _Task { name, picture, duty }

class _ProfileScreenState extends State<ProfileScreen> {
  late AppUser _user;
  final _name = TextEditingController();
  final _running = <_Task>{};
  bool _stale = false;

  @override
  void initState() {
    super.initState();
    _user = (widget.auth.state as SignedIn).user;
    _name.text = _user.fullName;
    widget.auth.addListener(_onAuthChanged);
    unawaited(_reload());
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuthChanged);
    _name.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    // Hết phiên thì cả màn sắp bị gỡ: giữ dữ liệu cũ tới lúc đó.
    if (widget.auth.state case SignedIn(:final user)) {
      // Không đè tên đang gõ dở.
      if (_name.text == _user.fullName) _name.text = user.fullName;
      setState(() => _user = user);
    }
  }

  /// Ảnh cần link ký mới, và hồ sơ có thể vừa đổi trên bản web.
  Future<void> _reload() async {
    var stale = false;
    try {
      await widget.profile.reload();
    } on SessionChangedFailure {
      return;
    } catch (_) {
      stale = true;
    }
    if (mounted) setState(() => _stale = stale);
  }

  /// Chạy một việc ghi rồi báo kết quả; việc cùng loại đang chạy thì bỏ qua.
  Future<void> _run(
    _Task task,
    Future<void> Function() action, {
    required String failed,
    String? done,
    String? Function(AppFailure failure)? explain,
  }) async {
    if (!_running.add(task)) return;
    setState(() {});
    String? message = done;
    try {
      await action();
    } on SessionChangedFailure {
      message = null;
    } on AppFailure catch (failure) {
      message = failure.outcomeUnknown
          ? ProfileStrings.outcomeUnknown
          : explain?.call(failure) ?? '$failed ${failureText(failure)}';
    } catch (_) {
      message = failed;
    }
    _running.remove(task);
    if (!mounted) return;
    setState(() {});
    if (message != null) showSnack(context, message);
  }

  Future<void> _saveName() async {
    final name = _name.text.trim();
    FocusScope.of(context).unfocus();
    if (name.isEmpty) {
      showSnack(context, ProfileStrings.nameRequired);
      return;
    }
    await _run(
      _Task.name,
      () => widget.profile.rename(name),
      failed: ProfileStrings.nameFailed,
      done: ProfileStrings.nameSaved,
    );
    if (mounted && _user.fullName == name) _name.text = name;
  }

  Future<void> _changePicture() async {
    final source = await showModalBottomSheet<_Source>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(AppStrings.fromLibrary),
              onTap: () => Navigator.of(context).pop(_Source.library),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(AppStrings.fromCamera),
              onTap: () => Navigator.of(context).pop(_Source.camera),
            ),
          ],
        ),
      ),
    );
    if (!mounted || source == null || _running.contains(_Task.picture)) return;
    final camera = source == _Source.camera;
    final PickedImages picked;
    try {
      picked = camera
          ? await widget.images.capture()
          : await widget.images.pick(limit: 1);
    } catch (error) {
      if (mounted) showSnack(context, _pickError(error, camera: camera));
      return;
    }
    if (!mounted) return;
    final image = picked.images.firstOrNull;
    if (image == null) {
      if (picked.rejected > 0) {
        showSnack(context, ProfileStrings.pictureRejected);
      }
      return;
    }
    await _run(
      _Task.picture,
      () => widget.profile.setPicture(image),
      failed: ProfileStrings.pictureFailed,
      done: ProfileStrings.pictureSaved,
      explain: (failure) => switch (failure) {
        BadRequestFailure() ||
        ValidationFailure() => ProfileStrings.pictureRejected,
        _ => null,
      },
    );
  }

  static String _pickError(
    Object error, {
    required bool camera,
  }) => switch (error) {
    ImagePickException(error: ImagePickError.permissionDenied) =>
      camera ? AppStrings.cameraPermissionBody : AppStrings.imagePermissionBody,
    ImagePickException(error: ImagePickError.unreadable) =>
      ProfileStrings.pictureRejected,
    _ => camera ? AppStrings.cameraUnavailable : AppStrings.libraryUnavailable,
  };

  Future<void> _removePicture() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text(ProfileStrings.removePictureTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(ProfileStrings.removePicture),
          ),
        ],
      ),
    );
    if (!mounted || !(confirmed ?? false)) return;
    await _run(
      _Task.picture,
      widget.profile.removePicture,
      failed: ProfileStrings.pictureFailed,
      done: ProfileStrings.pictureRemoved,
    );
  }

  Future<void> _changePassword() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PasswordScreen(widget.profile)),
    );
    if (mounted && (changed ?? false)) {
      showSnack(context, ProfileStrings.passwordChanged);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(ProfileStrings.title)),
    body: SafeArea(
      child: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          children: [
            if (_stale) _staleRow(),
            SectionCard(children: [_picture()]),
            SectionCard(
              children: [
                SwitchListTile(
                  title: const Text(ProfileStrings.onDuty),
                  subtitle: Text(
                    _user.isOnline ?? false
                        ? ProfileStrings.onDutyOn
                        : ProfileStrings.onDutyOff,
                  ),
                  value: _user.isOnline ?? false,
                  onChanged: _running.contains(_Task.duty)
                      ? null
                      : (online) => unawaited(
                          _run(
                            _Task.duty,
                            () => widget.profile.setOnline(online),
                            failed: ProfileStrings.onDutyFailed,
                          ),
                        ),
                ),
              ],
            ),
            SectionCard(
              title: ProfileStrings.info,
              children: [
                _nameField(),
                FactRow(
                  '${ProfileStrings.email} · ${ProfileStrings.emailOnWeb}',
                  _user.email,
                ),
                if (_user.roleName case final role?)
                  FactRow(ProfileStrings.role, role),
              ],
            ),
            SectionCard(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text(ProfileStrings.changePassword),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => unawaited(_changePassword()),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _staleRow() => Container(
    color: AppColors.of(context).waitingBackground,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: const Text(ProfileStrings.reloadFailed),
        ),
        TextButton(
          onPressed: () => unawaited(_reload()),
          child: const Text(AppStrings.retry),
        ),
      ],
    ),
  );

  Widget _picture() {
    final busy = _running.contains(_Task.picture);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        spacing: AppSpacing.sm,
        children: [
          Semantics(
            image: true,
            label: ProfileStrings.picture,
            child: UserAvatar(
              user: _user,
              picture: widget.profile.pictureOf(_user),
              radius: 48,
            ),
          ),
          if (busy)
            Semantics(
              container: true,
              liveRegion: true,
              child: const Text(ProfileStrings.savingPicture),
            ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton(
                onPressed: busy ? null : () => unawaited(_changePicture()),
                child: const Text(ProfileStrings.changePicture),
              ),
              if (_user.profilePic != null)
                TextButton(
                  onPressed: busy ? null : () => unawaited(_removePicture()),
                  child: const Text(ProfileStrings.removePicture),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _nameField() {
    final saving = _running.contains(_Task.name);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) {
          final changed = value.text.trim() != _user.fullName;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              TextField(
                controller: _name,
                readOnly: saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(
                    ProfileStrings.nameMaxLength,
                  ),
                ],
                onSubmitted: (_) {
                  if (changed && !saving) unawaited(_saveName());
                },
                decoration: const InputDecoration(
                  labelText: ProfileStrings.fullName,
                ),
              ),
              if (changed || saving)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton(
                    onPressed: saving ? null : () => unawaited(_saveName()),
                    child: Text(
                      saving ? ProfileStrings.saving : ProfileStrings.save,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

enum _Source { library, camera }
