import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/state/update_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Arabic Material 3 dialog presenting an available APK update, streaming
/// download progress, unknown-sources permission guidance, and one-tap install.
class UpdateDialog extends StatelessWidget {
  const UpdateDialog({super.key});

  static Future<void> show(BuildContext context) {
    final provider = context.read<UpdateProvider>();
    final mandatory = provider.availableUpdate?.mandatory ?? false;
    return showDialog<void>(
      context: context,
      barrierDismissible: !mandatory,
      builder: (_) => const UpdateDialog(),
    );
  }

  static String _formatBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UpdateProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final manifest = provider.availableUpdate;
    final currentVersion =
        provider.installedInfo?.versionName ?? kFallbackVersionName;
    final status = provider.status;
    final isMandatory = manifest?.mandatory ?? false;
    final isDownloading = status == UpdateFlowStatus.downloading;

    return PopScope(
      canPop: !isMandatory && !isDownloading,
      child: AlertDialog(
        key: const Key('update_dialog'),
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(
            status == UpdateFlowStatus.needsPermission
                ? Icons.admin_panel_settings_rounded
                : Icons.system_update_rounded,
            color: colors.primary,
            size: 28,
          ),
        ),
        title: Text(
          manifest == null
              ? 'تحديث التطبيق'
              : 'يتوفر تحديث جديد v${manifest.versionName}',
          textAlign: TextAlign.center,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (manifest != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          'الحالي: v$currentVersion',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(Icons.arrow_back_rounded, size: 16),
                      ),
                      Flexible(
                        child: Text(
                          'الجديد: v${manifest.versionName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (manifest != null &&
                  manifest.releaseNotes.isNotEmpty) ...<Widget>[
                Text(
                  'ما الجديد في هذا التحديث:',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    manifest.releaseNotes,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              // Safety assurance badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.verified_user_rounded,
                      size: 18,
                      color: Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'سيتم التحديث مع الحفاظ على جميع مصروفاتك وإعداداتك.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF15803D),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (isDownloading) ...<Widget>[
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: provider.progress?.fraction,
                  borderRadius: BorderRadius.circular(6),
                  minHeight: 8,
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        provider.progress?.totalBytes != null
                            ? '${_formatBytes(provider.progress!.receivedBytes)} / ${_formatBytes(provider.progress!.totalBytes!)}'
                            : _formatBytes(provider.progress?.receivedBytes ?? 0),
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (provider.progress?.percent != null)
                      Text(
                        '${provider.progress!.percent}%',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
              if (status == UpdateFlowStatus.needsPermission) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'اكتمل التحميل! لتثبيت التحديث، اسمح لتطبيق "مصاريفي" بتثبيت التطبيقات من الإعدادات ثم اضغط "تثبيت التحديث الآن".',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFB45309),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (status == UpdateFlowStatus.error &&
                  provider.errorMessage != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    provider.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: _buildActions(context, provider, isMandatory),
      ),
    );
  }

  List<Widget> _buildActions(
    BuildContext context,
    UpdateProvider provider,
    bool isMandatory,
  ) {
    switch (provider.status) {
      case UpdateFlowStatus.downloading:
        return <Widget>[
          TextButton(
            key: const Key('cancel_update_download_button'),
            onPressed: provider.cancelDownload,
            child: const Text('إلغاء التحميل'),
          ),
        ];

      case UpdateFlowStatus.needsPermission:
        return <Widget>[
          OutlinedButton.icon(
            onPressed: provider.openPermissionSettings,
            icon: const Icon(Icons.settings_rounded, size: 18),
            label: const Text('فتح إعدادات السماح'),
          ),
          FilledButton.icon(
            onPressed: provider.retryInstall,
            icon: const Icon(Icons.install_mobile_rounded, size: 18),
            label: const Text('تثبيت التحديث الآن'),
          ),
        ];

      case UpdateFlowStatus.readyToInstall:
        return <Widget>[
          if (!isMandatory)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إغلاق'),
            ),
          FilledButton.icon(
            onPressed: provider.retryInstall,
            icon: const Icon(Icons.install_mobile_rounded, size: 18),
            label: const Text('تثبيت التحديث الآن'),
          ),
        ];

      case UpdateFlowStatus.error:
        return <Widget>[
          if (!isMandatory)
            TextButton(
              onPressed: () {
                provider.resetError();
                Navigator.of(context).pop();
              },
              child: const Text('إغلاق'),
            ),
          FilledButton.icon(
            onPressed: provider.startDownloadAndInstall,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('إعادة المحاولة'),
          ),
        ];

      case UpdateFlowStatus.idle:
      case UpdateFlowStatus.checking:
      case UpdateFlowStatus.updateAvailable:
      case UpdateFlowStatus.upToDate:
        return <Widget>[
          if (!isMandatory)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('لاحقاً'),
            ),
          FilledButton.icon(
            key: const Key('start_update_download_button'),
            onPressed: provider.startDownloadAndInstall,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('تحميل وتثبيت الآن'),
          ),
        ];
    }
  }
}
