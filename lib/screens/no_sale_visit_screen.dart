import 'package:flutter/material.dart';

import '../models/visit_context.dart';
import '../services/commercial_data_access.dart';
import '../services/commercial_database_locator.dart';
import '../services/commercial_database_validator.dart';
import '../services/commercial_read_only_connection.dart';
import '../services/operation_context_service.dart';
import '../services/order_persistence_gateway.dart';
import '../services/visit_registration_service.dart';

class NoSaleVisitScreen extends StatefulWidget {
  final Map<String, dynamic> client;
  final VisitContext contextData;

  const NoSaleVisitScreen({
    super.key,
    required this.client,
    required this.contextData,
  });

  @override
  State<NoSaleVisitScreen> createState() => _NoSaleVisitScreenState();
}

class _NoSaleVisitScreenState extends State<NoSaleVisitScreen> {
  static const _storageRootCandidates = [
    '/storage/emulated/0/Froid',
    '/storage/emulated/0/froid',
  ];

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _databasePath;
  _NoSaleIdentity? _identity;
  List<CommercialNoSaleReasonRecord> _reasons = const [];
  CommercialNoSaleReasonRecord? _selectedReason;

  @override
  void initState() {
    super.initState();
    _loadReasons();
  }

  Future<void> _loadReasons() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    CommercialReadOnlyConnection? connection;
    try {
      final identity = _resolveIdentity();
      if (identity == null) {
        _error = 'No se pudo resolver ruta, CTECLI_CODIGO_K o CTEDIR_CODIGO_K.';
        return;
      }

      final location = await _locateDatabase(identity);
      if (location == null || !location.isFound) {
        _error =
            'BD FROID no encontrada. Archivo esperado: '
            '${identity.expectedFileName}.';
        return;
      }

      final validation = await const CommercialDatabaseValidator().validate(
        location,
      );
      if (!validation.isValid) {
        _error =
            'BD FROID invalida o no operacional: ${validation.status.name}. '
            '${validation.failureReason ?? ''}';
        return;
      }

      connection = await CommercialReadOnlyConnection.open(validation);
      final dataAccess = CommercialDataAccess(connection);
      final reasons = await dataAccess.getNoSaleReasons();

      _identity = identity;
      _databasePath = location.resolvedPath;
      _reasons = reasons;
      _selectedReason = reasons.isEmpty ? null : reasons.first;
      if (reasons.isEmpty) {
        _error = 'La BD FROID no contiene motivos en CFG_NOVENTA.';
      }
    } catch (error) {
      _error = 'Error de lectura comercial: $error';
    } finally {
      await connection?.close();
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveVisit() async {
    final identity = _identity;
    final databasePath = _databasePath;
    final reason = _selectedReason;
    final reasonCode = reason?.code;
    if (identity == null || databasePath == null || reasonCode == null) {
      setState(() {
        _error = 'Selecciona un motivo de no compra.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final now = DateTime.now();
      final reference =
          await OrderPersistenceGateway(
            databasePath: databasePath,
          ).saveNoSaleVisit(
            NoSaleVisitInput(
              clientCode: identity.clientCode,
              addressCode: identity.addressCode,
              noSaleReasonCode: reasonCode,
              route: identity.route,
              openedAt: now,
              operationDate: now,
              latitude: widget.contextData.currentPosition?.latitude,
              longitude: widget.contextData.currentPosition?.longitude,
            ),
          );

      try {
        await _markAtlasVisit();
      } catch (_) {
        // La visita ya quedo persistida en FROID; no reportar falso fallo.
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Visita ${reference.visitFolio} guardada sin pedido.'),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo guardar la visita: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<void> _markAtlasVisit() async {
    final clientId = widget.contextData.customerId;
    final frequency = widget.contextData.frequency;
    if (clientId == null || frequency == null) return;

    await VisitRegistrationService().registerVisit(
      clientId: clientId,
      frequency: frequency,
      visitedToday: const [],
      sessionId: widget.contextData.sessionId,
    );
  }

  _NoSaleIdentity? _resolveIdentity() {
    final route =
        _asInt(widget.contextData.route) ??
        _asInt(widget.client['route']) ??
        OperationContextService.activeRoute;
    final frequency =
        _asInt(widget.contextData.frequency) ??
        _asInt(widget.client['frequency']) ??
        OperationContextService.activeFrequency;
    final clientCode = widget.client['external_id']?.toString().trim() ?? '';
    final addressCode =
        widget.client['external_branch_id']?.toString().trim() ?? '';

    if (route == null || clientCode.isEmpty || addressCode.isEmpty) {
      return null;
    }

    final routeCode = route.toString();
    return _NoSaleIdentity(
      route: route,
      frequency: frequency,
      routeCode: routeCode,
      mobilePin: routeCode,
      clientCode: clientCode,
      addressCode: addressCode,
      businessName: widget.client['business_name']?.toString() ?? '',
    );
  }

  Future<CommercialDatabaseLocationResult?> _locateDatabase(
    _NoSaleIdentity identity,
  ) async {
    CommercialDatabaseLocationResult? lastResult;
    for (final storageRoot in _storageRootCandidates) {
      final result = await CommercialDatabaseLocator(storageRoot: storageRoot)
          .locate(
            CommercialDatabaseIdentity(
              mobilePin: identity.mobilePin,
              routeCode: identity.routeCode,
            ),
          );

      if (result.isFound) return result;
      lastResult = result;
    }
    return lastResult;
  }

  int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final identity = _identity;
    return Scaffold(
      appBar: AppBar(title: const Text('VISITA SIN PEDIDO')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  if (_error != null) ...[
                    _errorCard(_error!),
                    const SizedBox(height: 12),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            identity?.businessName.isNotEmpty == true
                                ? identity!.businessName
                                : 'Cliente seleccionado',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (identity != null)
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _inlineBadge('FROG: ${identity.route}'),
                                _inlineBadge(identity.clientCode),
                                _inlineBadge(identity.addressCode),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Motivo de no compra',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<CommercialNoSaleReasonRecord>(
                            value: _selectedReason,
                            items: _reasons
                                .map(
                                  (reason) => DropdownMenuItem(
                                    value: reason,
                                    child: Text(reason.displayText),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: _saving
                                ? null
                                : (value) {
                                    setState(() {
                                      _selectedReason = value;
                                    });
                                  },
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _saving || _selectedReason == null
                                ? null
                                : _saveVisit,
                            icon: const Icon(Icons.check),
                            label: Text(
                              _saving ? 'GUARDANDO' : 'GUARDAR VISITA',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _errorCard(String error) {
    return Card(
      color: Colors.orange.shade50,
      child: ListTile(
        leading: const Icon(Icons.error_outline),
        title: const Text('No se pudo continuar'),
        subtitle: Text(error),
      ),
    );
  }

  Widget _inlineBadge(String text) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFE8EEF9),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(text),
      ),
    );
  }
}

class _NoSaleIdentity {
  final int route;
  final int? frequency;
  final String routeCode;
  final String mobilePin;
  final String clientCode;
  final String addressCode;
  final String businessName;

  const _NoSaleIdentity({
    required this.route,
    required this.frequency,
    required this.routeCode,
    required this.mobilePin,
    required this.clientCode,
    required this.addressCode,
    required this.businessName,
  });

  String get expectedFileName {
    return CommercialDatabaseLocator.buildExpectedFileName(
      mobilePin: mobilePin,
      routeCode: routeCode,
    );
  }
}
