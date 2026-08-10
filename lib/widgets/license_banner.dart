import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../license/license_service.dart';

class LicenseBanner extends StatefulWidget {
  final LicenseService service;

  const LicenseBanner({super.key, required this.service});

  @override
  State<LicenseBanner> createState() => _LicenseBannerState();
}

class _LicenseBannerState extends State<LicenseBanner> {
  String? token;
  String? deviceId;
  LicenseStatus? status;
  DateTime? expirationDate;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await widget.service.getToken();
    final id = await widget.service.getDeviceId();
    final currentStatus = await widget.service.getStatus();
    final expires = await widget.service.getExpirationDate();

    if (!mounted) return;

    setState(() {
      token = t;
      deviceId = id;
      status = currentStatus;
      expirationDate = expires;
    });
  }

  DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  Future<void> _copy() async {
    if (deviceId == null) return;

    await Clipboard.setData(ClipboardData(text: deviceId!));

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('ID copiado')));
  }

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(DateTime.now());
    final expirationDay = expirationDate != null
        ? _dateOnly(expirationDate!)
        : null;
    final daysLeft = expirationDay != null
        ? expirationDay.difference(today).inDays
        : -1;
    final isRenewalWarning =
        status == LicenseStatus.valid &&
        expirationDay != null &&
        daysLeft >= 0 &&
        daysLeft <= 10;

    if (!isRenewalWarning || deviceId == null) return const SizedBox();

    final label = daysLeft <= 0
        ? 'hoy'
        : daysLeft == 1
        ? 'manana'
        : '$daysLeft dias';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      color: Colors.orange.shade900,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Token: ${token ?? '-'}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              Expanded(
                child: Text(
                  'ID: ${deviceId!.substring(0, 10)}...',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
              TextButton(
                onPressed: _copy,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Copiar',
                  style: TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  daysLeft <= 5
                      ? 'Quedan $label'
                      : 'Vencimiento en $label',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.schedule, size: 16, color: Colors.white70),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Actualice antes de la fecha para evitar bloqueo.',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 10),
          const Text(
            'Comuniquese con el administrador para actualizar la licencia.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
