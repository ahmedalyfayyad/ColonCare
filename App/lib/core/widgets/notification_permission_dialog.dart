import 'package:coloncare/core/utils/notification_integrator.dart';
import 'package:flutter/material.dart';

class NotificationPermissionDialog {
  static Future<bool> showIfNeeded(BuildContext context) async {
    final integrator = MedicineNotificationIntegrator();
    if (await integrator.checkNotificationPermissions()) return true;

    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => AlertDialog(
            title: const Text('Enable reminders'),
            content: const Text(
              'Allow notifications and exact alarms so medicine reminders fire on time.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Later'),
              ),
              ElevatedButton(
                onPressed: () async {
                  await integrator.requestNotificationPermissions();
                  if (!context.mounted) return;
                  Navigator.pop(
                    context,
                    await integrator.checkNotificationPermissions(),
                  );
                },
                child: const Text('Enable'),
              ),
            ],
          ),
        ) ??
        false;
  }
}
