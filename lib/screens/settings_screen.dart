import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../config/routes.dart';
import '../services/storage_service.dart';
import '../services/notification_service.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final auth = Provider.of<AuthProvider>(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          children: [
            ListTile(
              leading: const Icon(Icons.health_and_safety_rounded),
              title: const Text('Device checks'),
              subtitle: const Text(
                'Offline storage, notifications and hardware',
              ),
              onTap: () => Navigator.pushNamed(context, AppRoutes.deviceChecks),
            ),
            // Appearance Section
            const Text(
              'Appearance',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.palette_outlined,
                      color: AppTheme.primaryColor,
                    ),
                    title: const Text('Theme Mode'),
                    subtitle: Text(
                      settings.themeMode == ThemeMode.dark
                          ? 'Dark Mode'
                          : settings.themeMode == ThemeMode.light
                          ? 'Light Mode'
                          : 'System Default',
                    ),
                    trailing: DropdownButton<ThemeMode>(
                      value: settings.themeMode,
                      underline: const SizedBox(),
                      onChanged: (val) {
                        if (val != null) settings.setThemeMode(val);
                      },
                      items: const [
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text('Dark'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text('Light'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text('System'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Notifications Section
            const Text(
              'Notifications',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            Card(
              child: SwitchListTile(
                secondary: const Icon(
                  Icons.notifications_outlined,
                  color: AppTheme.secondaryColor,
                ),
                title: const Text('Push Notifications'),
                subtitle: const Text('Alerts for messages and incoming calls'),
                value: settings.notificationsEnabled,
                onChanged: (val) async {
                  if (val && !await NotificationService().requestPermission()) {
                    return;
                  }
                  await settings.setNotificationsEnabled(val);
                },
              ),
            ),
            const SizedBox(height: 24),

            // Security & Biometrics
            const Text(
              'Security & App Lock',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(
                      Icons.fingerprint_rounded,
                      color: AppTheme.primaryColor,
                    ),
                    title: const Text('Biometric Authentication'),
                    subtitle: const Text(
                      'Require fingerprint/face unlock to open',
                    ),
                    value: auth.isBiometricEnabled,
                    onChanged:
                        auth.isBiometricAvailable || auth.isBiometricEnabled
                        ? (val) => auth.setBiometricEnabled(val)
                        : null,
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(
                      Icons.timer_outlined,
                      color: Colors.amber,
                    ),
                    title: const Text('Auto-Lock Timeout'),
                    subtitle: Text(
                      'Lock after ${settings.autoLockMinutes} min in background',
                    ),
                    trailing: DropdownButton<int>(
                      value: settings.autoLockMinutes,
                      underline: const SizedBox(),
                      onChanged: (val) {
                        if (val != null) settings.setAutoLockMinutes(val);
                      },
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Immediately')),
                        DropdownMenuItem(value: 1, child: Text('1 Minute')),
                        DropdownMenuItem(value: 5, child: Text('5 Minutes')),
                        DropdownMenuItem(value: 15, child: Text('15 Minutes')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Storage & Cache
            const Text(
              'Storage & Data',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.cleaning_services_rounded,
                  color: AppTheme.accentGreen,
                ),
                title: const Text('Clear Local Cache'),
                subtitle: const Text(
                  'Remove downloaded files; keep messages and queued attachments',
                ),
                onTap: () async {
                  try {
                    final count = await StorageService.clearDownloadCache();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Removed $count cached files. Saved messages were kept.',
                        ),
                      ),
                    );
                  } catch (_) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Could not clear the download cache.'),
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
