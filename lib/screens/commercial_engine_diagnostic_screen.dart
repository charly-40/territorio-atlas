import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/commercial_context_resolver.dart';
import '../services/commercial_data_access.dart';
import '../services/commercial_database_locator.dart';
import '../services/commercial_database_validator.dart';
import '../services/commercial_read_only_connection.dart';
import '../services/price_engine.dart';
import '../services/product_availability_resolver.dart';

class CommercialEngineDiagnosticScreen extends StatefulWidget {
  const CommercialEngineDiagnosticScreen({super.key});

  @override
  State<CommercialEngineDiagnosticScreen> createState() {
    return _CommercialEngineDiagnosticScreenState();
  }
}

class _CommercialEngineDiagnosticScreenState
    extends State<CommercialEngineDiagnosticScreen> {
  static const _packageName = 'com.example.tracker_osm';

  final _storageRootController = TextEditingController();
  final _mobilePinController = TextEditingController();
  final _routeController = TextEditingController();
  final _clientController = TextEditingController();
  final _addressController = TextEditingController();
  final _portfolioController = TextEditingController();
  final _deliveryDateController = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 10),
  );

  var _running = false;
  _DiagnosticReport? _report;

  @override
  void dispose() {
    _storageRootController.dispose();
    _mobilePinController.dispose();
    _routeController.dispose();
    _clientController.dispose();
    _addressController.dispose();
    _portfolioController.dispose();
    _deliveryDateController.dispose();
    super.dispose();
  }

  Future<void> _runDiagnostic() async {
    if (_running) return;

    setState(() {
      _running = true;
      _report = null;
    });

    CommercialReadOnlyConnection? connection;
    final steps = <_DiagnosticStep>[];
    CommercialContext? contextResult;
    ProductAvailabilityResult? productsResult;
    final productRows = <_DiagnosticProductRow>[];

    try {
      final locator = CommercialDatabaseLocator(
        storageRoot: _storageRootController.text,
      );
      final location = await locator.locate(
        CommercialDatabaseIdentity(
          mobilePin: _mobilePinController.text,
          routeCode: _routeController.text,
        ),
      );
      steps.add(
        _DiagnosticStep(
          title: 'Localizacion BD',
          ok: location.isFound,
          detail: [
            'estado: ${location.status.name}',
            'archivo esperado: ${location.expectedFileName}',
            if (location.resolvedPath != null) 'ruta: ${location.resolvedPath}',
            if (location.failureReason != null) location.failureReason!,
          ].join('\n'),
        ),
      );
      if (!location.isFound) {
        _finish(steps: steps);
        return;
      }

      final validation = await const CommercialDatabaseValidator().validate(
        location,
      );
      steps.add(
        _DiagnosticStep(
          title: 'Validacion SQLite/FROID',
          ok: validation.isValid,
          detail: [
            'estado: ${validation.status.name}',
            'integridad: ${validation.integrityCheckResult ?? 'N/D'}',
            'tablas fundamentales: ${validation.fundamentalTablesDetected.join(', ')}',
            if (validation.missingFundamentalTables.isNotEmpty)
              'faltantes: ${validation.missingFundamentalTables.join(', ')}',
            if (validation.failureReason != null) validation.failureReason!,
          ].join('\n'),
        ),
      );
      if (!validation.isValid) {
        _finish(steps: steps);
        return;
      }

      connection = await CommercialReadOnlyConnection.open(validation);
      steps.add(
        _DiagnosticStep(
          title: 'Conexion read-only',
          ok: connection.isOpen,
          detail: connection.isOpen
              ? 'Conexion abierta en modo solo lectura.'
              : 'La conexion no quedo abierta.',
        ),
      );

      final dataAccess = CommercialDataAccess(connection);
      final contextResolution = await CommercialContextResolver(dataAccess)
          .resolve(
            clientCode: _clientController.text,
            addressCode: _addressController.text,
          );
      steps.add(
        _DiagnosticStep(
          title: 'Contexto cliente/direccion',
          ok: contextResolution.isResolved,
          detail: [
            'estado: ${contextResolution.status.name}',
            if (contextResolution.failureReason != null)
              contextResolution.failureReason!,
          ].join('\n'),
        ),
      );
      if (!contextResolution.isResolved) {
        _finish(steps: steps);
        return;
      }

      contextResult = contextResolution.context;
      final explicitPortfolio = _portfolioController.text.trim();
      if (explicitPortfolio.isEmpty) {
        steps.add(
          const _DiagnosticStep(
            title: 'Portafolio explicito',
            ok: false,
            detail:
                'Ingresa manualmente el CFGPTF_CODIGO_K a consultar. No se eligio automaticamente.',
          ),
        );
        _finish(steps: steps, context: contextResult);
        return;
      }

      productsResult = await ProductAvailabilityResolver(
        dataAccess,
      ).resolve(context: contextResult!, portfolioCode: explicitPortfolio);
      steps.add(
        _DiagnosticStep(
          title: 'Productos por portafolio/lista',
          ok: productsResult.status == ProductAvailabilityStatus.available,
          detail: [
            'estado: ${productsResult.status.name}',
            'productos: ${productsResult.products.length}',
            if (productsResult.failureReason != null)
              productsResult.failureReason!,
          ].join('\n'),
        ),
      );
      if (productsResult.status != ProductAvailabilityStatus.available) {
        _finish(
          steps: steps,
          context: contextResult,
          productsResult: productsResult,
        );
        return;
      }

      final priceEngine = PriceEngine(dataAccess);
      final deliveryDate = _deliveryDateController.text.trim();
      for (final product in productsResult.products) {
        final priceRows = <_DiagnosticPriceRow>[];
        for (final multiple in product.multiples) {
          final unitCode = multiple.unitCode?.trim() ?? '';
          if (unitCode.isEmpty) continue;

          final price = await priceEngine.resolve(
            PriceEngineInput(
              productCode: product.productCode,
              unitCode: unitCode,
              priceListCode: product.priceListCode,
              deliveryDate: deliveryDate,
              multiple: multiple,
            ),
          );
          priceRows.add(
            _DiagnosticPriceRow(
              unitCode: unitCode,
              multiplier: multiple.multiplier,
              status: price.status.name,
              price: price.price?.listPrice,
              includesTaxes: price.price?.priceIncludesTaxes,
              startDate: price.price?.startDate,
              endDate: price.price?.endDate,
              failureReason: price.failureReason,
            ),
          );
        }

        productRows.add(
          _DiagnosticProductRow(
            productCode: product.productCode,
            productName: _productName(product.productFields),
            prices: priceRows,
          ),
        );
      }

      steps.add(
        _DiagnosticStep(
          title: 'Precio base vigente',
          ok: true,
          detail:
              'Se consultaron precios por producto/unidad/lista/fecha sin calcular impuestos, descuentos ni combos.',
        ),
      );

      _finish(
        steps: steps,
        context: contextResult,
        productsResult: productsResult,
        products: productRows,
      );
    } catch (error) {
      steps.add(
        _DiagnosticStep(
          title: 'Error de lectura',
          ok: false,
          detail: error.toString(),
        ),
      );
      _finish(
        steps: steps,
        context: contextResult,
        productsResult: productsResult,
        products: productRows,
      );
    } finally {
      await connection?.close();
      if (mounted) {
        setState(() {
          _running = false;
        });
      }
    }
  }

  void _finish({
    required List<_DiagnosticStep> steps,
    CommercialContext? context,
    ProductAvailabilityResult? productsResult,
    List<_DiagnosticProductRow> products = const [],
  }) {
    if (!mounted) return;
    setState(() {
      _report = _DiagnosticReport(
        steps: List<_DiagnosticStep>.unmodifiable(steps),
        context: context,
        productsResult: productsResult,
        products: List<_DiagnosticProductRow>.unmodifiable(products),
      );
    });
  }

  String _productName(Map<String, Object?> fields) {
    const candidates = [
      'PRODUC_DESCRIPCION',
      'PRODUC_DESCRIP',
      'PRODUC_NOMBRE',
      'PRODUC_DESCCORTA',
      'PRODUC_DESCRIPCION_LARGA',
    ];
    for (final key in candidates) {
      final value = fields[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'Descripcion no disponible';
  }

  Future<void> _openManageStoragePermission() async {
    try {
      final intent = AndroidIntent(
        action: 'android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION',
        data: 'package:$_packageName',
        flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
      );
      await intent.launch();
    } catch (_) {
      try {
        final intent = AndroidIntent(
          action: 'android.settings.MANAGE_ALL_FILES_ACCESS_PERMISSION',
          flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
        );
        await intent.launch();
      } catch (_) {
        await openAppSettings();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Diagnostico motor comercial')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _sectionTitle('Entrada tecnica'),
            _pathShortcuts(),
            _field(
              controller: _storageRootController,
              label: 'Raiz almacenamiento FROID',
              hint: '/storage/emulated/0/Froid',
            ),
            Row(
              children: [
                Expanded(
                  child: _field(
                    controller: _mobilePinController,
                    label: 'mobilePin',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _field(
                    controller: _routeController,
                    label: 'codigo ruta',
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: _field(
                    controller: _clientController,
                    label: 'CTECLI_CODIGO_K',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _field(
                    controller: _addressController,
                    label: 'CTEDIR_CODIGO_K',
                  ),
                ),
              ],
            ),
            _field(
              controller: _portfolioController,
              label: 'CFGPTF_CODIGO_K explicito',
              hint: 'No se selecciona automaticamente',
            ),
            _field(
              controller: _deliveryDateController,
              label: 'Fecha entrega YYYY-MM-DD',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _openManageStoragePermission,
              icon: const Icon(Icons.folder_open),
              label: const Text('Abrir permiso de archivos Android'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _running ? null : _runDiagnostic,
              icon: _running
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow),
              label: Text(_running ? 'Consultando...' : 'Ejecutar diagnostico'),
            ),
            const SizedBox(height: 22),
            if (_report != null) _reportView(_report!),
          ],
        ),
      ),
    );
  }

  Widget _pathShortcuts() {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        ActionChip(
          label: const Text('/storage/emulated/0/Froid'),
          onPressed: () {
            _storageRootController.text = '/storage/emulated/0/Froid';
          },
        ),
        ActionChip(
          label: const Text('/storage/emulated/0/froid'),
          onPressed: () {
            _storageRootController.text = '/storage/emulated/0/froid';
          },
        ),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          labelText: label,
          hintText: hint,
        ),
      ),
    );
  }

  Widget _reportView(_DiagnosticReport report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle('Estados'),
        ...report.steps.map(_stepCard),
        if (report.context != null) ...[
          _sectionTitle('Contexto comercial'),
          _contextCard(report.context!),
        ],
        if (report.productsResult != null) ...[
          _sectionTitle('Productos y precios'),
          Text('Estado productos: ${report.productsResult!.status.name}'),
          const SizedBox(height: 8),
        ],
        ...report.products.map(_productCard),
      ],
    );
  }

  Widget _stepCard(_DiagnosticStep step) {
    return Card(
      child: ListTile(
        leading: Icon(
          step.ok ? Icons.check_circle : Icons.error_outline,
          color: step.ok ? Colors.green.shade700 : Colors.orange.shade800,
        ),
        title: Text(step.title),
        subtitle: Text(step.detail),
      ),
    );
  }

  Widget _contextCard(CommercialContext context) {
    final rows = <String, Object?>{
      'CTECLI_CODIGO_K': context.clientCode,
      'CTEDIR_CODIGO_K': context.addressCode,
      'VTAPRL_CODIGO_K': context.priceListCode,
      'CFGPTF_CODIGO_K': context.portfolios.standardPortfolioCode,
      'CFGPTF_CODIGO_K_PRI': context.portfolios.priorityPortfolioCode,
      'CFGPTF_CODIGO_KPRE': context.portfolios.presalePortfolioCode,
      'CFGPTF_CODIGO_K_PRIPRE': context.portfolios.priorityPresalePortfolioCode,
      'CFGPTF_CODIGO_KPSUG': context.portfolios.suggestedPortfolioCode,
      'CFGPTF_CODIGO_K_PRIPSUG':
          context.portfolios.prioritySuggestedPortfolioCode,
      'CTECAN_CODIGO_K': context.channelCode,
      'CTETPO_CODIGO_K': context.clientTypeCode,
      'CTEGPO_DESCUENTO': context.discountGroup,
      'CTECLI_DIASCREDITO': context.credit.creditDays,
      'CTECLI_LIMITECREDI': context.credit.creditLimit,
      'CTECLI_EXENTO': context.flags.taxExemptFlag,
      'CTECLI_MANEJACARGOS': context.flags.managesChargesFlag,
      'CTECLI_DSCANTIMP': context.flags.discountsBeforeTaxesFlag,
      'CTECLI_DESGLOSAIEPS': context.flags.iepsBreakdownFlag,
      'CTEDIR_IVAFRONTERA': context.borderIvaFlag,
      'CTEDIR_CP': context.postalCode,
      'Impuestos cliente': context.taxes.length,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rows.entries.map((entry) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('${entry.key}: ${entry.value ?? 'N/D'}'),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _productCard(_DiagnosticProductRow product) {
    return Card(
      child: ExpansionTile(
        title: Text(product.productCode),
        subtitle: Text(product.productName),
        children: [
          if (product.prices.isEmpty)
            const ListTile(
              dense: true,
              title: Text('Sin unidades/precios resolubles'),
            )
          else
            ...product.prices.map((price) {
              return ListTile(
                dense: true,
                title: Text(
                  'Unidad ${price.unitCode}  Multiplo ${price.multiplier ?? 'N/D'}',
                ),
                subtitle: Text(
                  [
                    'estado: ${price.status}',
                    'precio: ${price.price ?? 'N/D'}',
                    'incluye impuestos: ${price.includesTaxes == null ? 'N/D' : price.includesTaxes}',
                    'vigencia: ${price.startDate ?? 'N/D'} - ${price.endDate ?? 'N/D'}',
                    if (price.failureReason != null) price.failureReason!,
                  ].join('\n'),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _DiagnosticReport {
  final List<_DiagnosticStep> steps;
  final CommercialContext? context;
  final ProductAvailabilityResult? productsResult;
  final List<_DiagnosticProductRow> products;

  const _DiagnosticReport({
    required this.steps,
    required this.context,
    required this.productsResult,
    required this.products,
  });
}

class _DiagnosticStep {
  final String title;
  final bool ok;
  final String detail;

  const _DiagnosticStep({
    required this.title,
    required this.ok,
    required this.detail,
  });
}

class _DiagnosticProductRow {
  final String productCode;
  final String productName;
  final List<_DiagnosticPriceRow> prices;

  const _DiagnosticProductRow({
    required this.productCode,
    required this.productName,
    required this.prices,
  });
}

class _DiagnosticPriceRow {
  final String unitCode;
  final num? multiplier;
  final String status;
  final num? price;
  final bool? includesTaxes;
  final String? startDate;
  final String? endDate;
  final String? failureReason;

  const _DiagnosticPriceRow({
    required this.unitCode,
    required this.multiplier,
    required this.status,
    required this.price,
    required this.includesTaxes,
    required this.startDate,
    required this.endDate,
    required this.failureReason,
  });
}
