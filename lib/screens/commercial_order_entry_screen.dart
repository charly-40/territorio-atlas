import 'package:flutter/material.dart';

import '../controllers/order_capture_controller.dart';
import '../models/order_capture.dart';
import '../models/visit_context.dart';
import '../services/commercial_context_resolver.dart';
import '../services/commercial_data_access.dart';
import '../services/commercial_database_locator.dart';
import '../services/commercial_database_validator.dart';
import '../services/commercial_read_only_connection.dart';
import '../services/combo_engine.dart';
import '../services/existing_order_loader.dart';
import '../services/order_delivery_observation_service.dart';
import '../services/operation_context_service.dart';
import '../services/operational_date_resolver.dart';
import '../services/order_ticket_data_service.dart';
import '../services/order_persistence_gateway.dart';
import '../services/price_engine.dart';
import '../services/product_availability_resolver.dart';
import '../services/product_code_normalizer.dart';
import 'order_ticket_screen.dart';

class CommercialOrderEntryScreen extends StatefulWidget {
  final Map<String, dynamic> client;
  final VisitContext contextData;

  const CommercialOrderEntryScreen({
    super.key,
    required this.client,
    required this.contextData,
  });

  @override
  State<CommercialOrderEntryScreen> createState() {
    return _CommercialOrderEntryScreenState();
  }
}

class _CommercialOrderEntryScreenState
    extends State<CommercialOrderEntryScreen> {
  static const Color _orderBackground = Color(0xFF0D1117);
  static const Color _orderSurface = Color(0xFF161B22);
  static const Color _orderField = Color(0xFF0F1623);
  static const Color _orderInk = Color(0xFFE6EDF3);
  static const Color _orderMuted = Color(0xFF9DA7B3);
  static const Color _orderBorder = Color(0xFF30363D);
  static const Color _orderAccent = Color(0xFF58A6FF);
  static const Color _orderBadgeSurface = Color(0xFF1F2A3A);
  static const Color _orderWarningSurface = Color(0xFF3A2A12);
  static const Color _orderWarningInk = Color(0xFFFFD78A);
  static const Color _orderError = Color(0xFFFF7B72);

  static const _storageRootCandidates =
      CommercialDatabaseLocator.standardStorageRoots;

  static const _productFilterKinds = [
    _ProductFilterKind.all,
    _ProductFilterKind.brand,
    _ProductFilterKind.presentation,
    _ProductFilterKind.manufacturer,
    _ProductFilterKind.line,
  ];

  bool _loading = true;
  String? _error;
  String? _selectedProductFilterValue;
  _ProductFilterKind _selectedProductFilterKind = _ProductFilterKind.all;
  _QuantityMode _selectedQuantityMode = _QuantityMode.oneUnit;
  String _selectedComboFolio = '';
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _captureCodeController = TextEditingController();
  final TextEditingController _captureBoxesController = TextEditingController(
    text: '',
  );
  final TextEditingController _capturePiecesController = TextEditingController(
    text: '',
  );
  final TextEditingController _observationsController = TextEditingController();
  final FocusNode _captureCodeFocus = FocusNode();
  final FocusNode _captureBoxesFocus = FocusNode();
  _CommercialOrderSnapshot? _snapshot;
  CommercialReadOnlyConnection? _connection;
  OrderCaptureController? _controller;

  @override
  void initState() {
    super.initState();
    _loadCommercialData();
  }

  Future<void> _loadCommercialData({
    String? portfolioCode,
    PersistedOrderIdentity? existingOrderIdentity,
    bool createNewOrder = false,
  }) async {
    await _connection?.close();
    _connection = null;
    _controller = null;
    setState(() {
      _loading = true;
      _error = null;
    });

    CommercialReadOnlyConnection? connection;

    try {
      final identity = _resolveIdentity();
      if (identity == null) {
        _finishWithError(
          'No se pudo resolver ruta, CTECLI_CODIGO_K o CTEDIR_CODIGO_K '
          'desde el cliente seleccionado.',
        );
        return;
      }

      final location = await _locateDatabase(identity);
      if (location == null || !location.isFound) {
        _finishWithError(
          'BD FROID no encontrada. Archivo esperado: '
          '${identity.expectedFileName}. Raices intentadas: '
          '${_storageRootCandidates.join(', ')}.',
          identity: identity,
        );
        return;
      }

      final validation = await const CommercialDatabaseValidator().validate(
        location,
      );
      if (!validation.isValid) {
        _finishWithError(
          'BD FROID invalida o no operacional: ${validation.status.name}. '
          '${validation.failureReason ?? ''}',
          identity: identity,
          databasePath: location.resolvedPath,
        );
        return;
      }

      connection = await CommercialReadOnlyConnection.open(validation);
      final dataAccess = CommercialDataAccess(connection);
      final contextResult = await CommercialContextResolver(dataAccess).resolve(
        clientCode: identity.clientCode,
        addressCode: identity.addressCode,
      );

      if (!contextResult.isResolved || contextResult.context == null) {
        _finishWithError(
          'Contexto comercial no resuelto: ${contextResult.status.name}. '
          '${contextResult.failureReason ?? ''}',
          identity: identity,
          databasePath: location.resolvedPath,
        );
        return;
      }

      final commercialContext = contextResult.context!;
      final portfolioOptions = _portfolioOptions(commercialContext);
      final effectivePortfolio = _resolveEffectivePortfolio(
        portfolioOptions,
        portfolioCode,
      );

      if (portfolioOptions.isEmpty) {
        _finishWithSnapshot(
          _CommercialOrderSnapshot(
            identity: identity,
            databasePath: location.resolvedPath,
            context: commercialContext,
            portfolioOptions: portfolioOptions,
            selectedPortfolioCode: null,
            products: const [],
            productStatus: 'portafolio no disponible',
            productFailureReason:
                'El contexto comercial no tiene productos disponibles.',
          ),
        );
        return;
      }

      if (effectivePortfolio == null) {
        _finishWithSnapshot(
          _CommercialOrderSnapshot(
            identity: identity,
            databasePath: location.resolvedPath,
            context: commercialContext,
            portfolioOptions: portfolioOptions,
            selectedPortfolioCode: null,
            products: const [],
            productStatus: 'seleccion pendiente',
            productFailureReason:
                'Selecciona explicitamente el portafolio a consultar.',
          ),
        );
        return;
      }

      final productsResult = await ProductAvailabilityResolver(
        dataAccess,
      ).resolve(context: commercialContext, portfolioCode: effectivePortfolio);

      if (productsResult.status != ProductAvailabilityStatus.available) {
        _finishWithSnapshot(
          _CommercialOrderSnapshot(
            identity: identity,
            databasePath: location.resolvedPath,
            context: commercialContext,
            portfolioOptions: portfolioOptions,
            selectedPortfolioCode: effectivePortfolio,
            products: const [],
            productStatus: productsResult.status.name,
            productFailureReason: productsResult.failureReason,
          ),
        );
        return;
      }

      final priceEngine = PriceEngine(dataAccess);
      final comboCandidates = await ComboEngine(dataAccess)
          .candidatesForProducts(
            context: commercialContext,
            products: productsResult.products,
          );
      final openedAt = DateTime.now();
      final operationDate = await const OperationalDateResolver()
          .resolveFromCommercialData(dataAccess, openedAt);
      final deliveryDate = openedAt.toIso8601String().substring(0, 10);
      final productRows = <_CommercialProductRow>[];

      for (final product in productsResult.products) {
        final priceRows = <_CommercialPriceRow>[];
        for (final multiple in product.multiples) {
          final unitCode = multiple.unitCode?.trim() ?? '';
          if (unitCode.isEmpty) continue;

          final priceResult = await priceEngine.resolve(
            PriceEngineInput(
              productCode: product.productCode,
              unitCode: unitCode,
              priceListCode: product.priceListCode,
              deliveryDate: deliveryDate,
              multiple: multiple,
            ),
          );

          priceRows.add(
            _CommercialPriceRow(
              unitCode: unitCode,
              multiplier: multiple.multiplier,
              priceStatus: priceResult.status.name,
              price: priceResult.price?.listPrice,
              aiDiFlag: priceResult.price?.aiDiListFlag,
              includesTaxes: priceResult.price?.priceIncludesTaxes,
              startDate: priceResult.price?.startDate,
              endDate: priceResult.price?.endDate,
              failureReason: priceResult.failureReason,
            ),
          );
        }

        productRows.add(
          _CommercialProductRow(
            source: product,
            productCode: product.productCode,
            productName: _productName(product.productFields),
            prices: priceRows,
          ),
        );
      }

      final existingOrders = await ExistingOrderLoader(dataAccess)
          .loadOpenOrders(
            clientCode: identity.clientCode,
            addressCode: identity.addressCode,
          );
      ExistingOrderLoadResult? existingOrder;
      if (existingOrderIdentity != null) {
        for (final order in existingOrders) {
          if (_sameOrderIdentity(order.identity, existingOrderIdentity)) {
            existingOrder = order;
            break;
          }
        }
        if (existingOrder == null) {
          _finishWithError(
            'El pedido seleccionado ya no esta disponible para edicion.',
            identity: identity,
            databasePath: location.resolvedPath,
          );
          return;
        }
      } else if (!createNewOrder && existingOrders.isNotEmpty) {
        _connection = connection;
        connection = null;
        _finishWithSnapshot(
          _CommercialOrderSnapshot(
            identity: identity,
            databasePath: location.resolvedPath,
            context: commercialContext,
            portfolioOptions: portfolioOptions,
            selectedPortfolioCode: effectivePortfolio,
            products: productRows,
            comboCandidates: comboCandidates,
            existingOrders: existingOrders,
            productStatus: productsResult.status.name,
            productFailureReason: productsResult.failureReason,
          ),
        );
        return;
      }
      final draftOpenedAt = existingOrder?.openedAt ?? openedAt;
      final draftOperationDate = existingOrder?.operationDate ?? operationDate;
      final draftDeliveryDate = existingOrder?.deliveryDate ?? openedAt;
      final deliveryObservation = existingOrder == null
          ? ''
          : await OrderDeliveryObservationService().getObservation(
              existingOrder.identity,
            );

      final controller = OrderCaptureController(
        visitContext: widget.contextData,
        client: widget.client,
        commercialContext: commercialContext,
        dataAccess: dataAccess,
        persistenceGateway: OrderPersistenceGateway(
          databasePath: location.resolvedPath!,
        ),
        draft: OrderDraft(
          header: OrderDraftHeader(
            clientCode: identity.clientCode,
            addressCode: identity.addressCode,
            priceListCode: commercialContext.priceListCode,
            portfolioCode: effectivePortfolio,
            openedAt: draftOpenedAt,
            operationDate: draftOperationDate,
            deliveryDate: draftDeliveryDate,
            sessionId: widget.contextData.sessionId,
            atlasClientId: widget.contextData.customerId,
            route: identity.route,
            frequency: identity.frequency,
            persistedOrder: existingOrder?.identity,
          ),
          lines: existingOrder?.lines ?? const [],
        ),
      );
      await controller.recalculate();
      _observationsController.text = deliveryObservation;

      _connection = connection;
      connection = null;
      _controller = controller;
      _finishWithSnapshot(
        _CommercialOrderSnapshot(
          identity: identity,
          databasePath: location.resolvedPath,
          context: commercialContext,
          portfolioOptions: portfolioOptions,
          selectedPortfolioCode: effectivePortfolio,
          products: productRows,
          comboCandidates: comboCandidates,
          existingOrders: const [],
          productStatus: productsResult.status.name,
          productFailureReason: productsResult.failureReason,
        ),
      );
    } catch (error) {
      _finishWithError('Error de lectura comercial: $error');
    } finally {
      await connection?.close();
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _connection?.close();
    _searchController.dispose();
    _captureCodeController.dispose();
    _captureBoxesController.dispose();
    _capturePiecesController.dispose();
    _observationsController.dispose();
    _captureCodeFocus.dispose();
    _captureBoxesFocus.dispose();
    super.dispose();
  }

  _ResolvedCommercialIdentity? _resolveIdentity() {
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
    final mobilePinCandidate = routeCode;

    return _ResolvedCommercialIdentity(
      route: route,
      frequency: frequency,
      routeCode: routeCode,
      mobilePin: mobilePinCandidate,
      clientCode: clientCode,
      addressCode: addressCode,
      businessName: widget.client['business_name']?.toString() ?? '',
      mobilePinSource:
          'ruta activa usada como candidato operativo [NO CONFIRMADO]',
    );
  }

  Future<CommercialDatabaseLocationResult?> _locateDatabase(
    _ResolvedCommercialIdentity identity,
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

  List<String> _portfolioOptions(CommercialContext context) {
    final values = [
      context.portfolios.standardPortfolioCode,
      context.portfolios.priorityPortfolioCode,
      context.portfolios.presalePortfolioCode,
      context.portfolios.priorityPresalePortfolioCode,
      context.portfolios.suggestedPortfolioCode,
      context.portfolios.prioritySuggestedPortfolioCode,
    ];

    return values
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
  }

  String? _resolveEffectivePortfolio(
    List<String> options,
    String? requestedPortfolio,
  ) {
    final requested = requestedPortfolio?.trim() ?? '';
    if (requested.isNotEmpty && options.contains(requested)) return requested;
    if (options.length == 1) return options.first;
    return null;
  }

  void _finishWithError(
    String error, {
    _ResolvedCommercialIdentity? identity,
    String? databasePath,
  }) {
    if (!mounted) return;
    setState(() {
      _error = error;
      _snapshot = identity == null
          ? null
          : _CommercialOrderSnapshot(
              identity: identity,
              databasePath: databasePath,
              context: null,
              portfolioOptions: const [],
              selectedPortfolioCode: null,
              products: const [],
              productStatus: 'error',
              productFailureReason: error,
            );
    });
  }

  void _finishWithSnapshot(_CommercialOrderSnapshot snapshot) {
    if (!mounted) return;
    setState(() {
      _snapshot = snapshot;
      _error = snapshot.productStatus == 'seleccion pendiente' ? null : _error;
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

  int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  bool _sameOrderIdentity(
    PersistedOrderIdentity left,
    PersistedOrderIdentity right,
  ) {
    return left.orderSeries == right.orderSeries &&
        left.orderFolio == right.orderFolio &&
        left.visitFolio == right.visitFolio &&
        left.orderState == right.orderState;
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final shouldChooseOrder =
        snapshot != null &&
        _controller == null &&
        snapshot.existingOrders.isNotEmpty;
    return Theme(
      data: _orderTheme(context),
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('PEDIDO'),
            bottom: shouldChooseOrder
                ? null
                : const TabBar(
                    tabs: [
                      Tab(text: 'PRODUCTOS'),
                      Tab(text: 'CAPTURA'),
                      Tab(text: 'DETALLE'),
                    ],
                  ),
          ),
          body: SafeArea(
            child: _loading && snapshot == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      if (_loading) const LinearProgressIndicator(),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: _errorCard(_error!),
                        ),
                      if (snapshot != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: _orderHeader(snapshot),
                        ),
                      if (snapshot != null)
                        Expanded(
                          child: shouldChooseOrder
                              ? _buildExistingOrderChoice(snapshot)
                              : TabBarView(
                                  children: [
                                    _buildProductsTab(snapshot),
                                    _buildCaptureTab(snapshot),
                                    _buildDetailTab(snapshot),
                                  ],
                                ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  ThemeData _orderTheme(BuildContext context) {
    final base = Theme.of(context);
    final textTheme = base.textTheme.apply(
      bodyColor: _orderInk,
      displayColor: _orderInk,
    );

    return base.copyWith(
      colorScheme: const ColorScheme.dark(
        primary: _orderAccent,
        secondary: Color(0xFFFFB86B),
        surface: _orderSurface,
        error: _orderError,
        outline: _orderBorder,
        onPrimary: Colors.white,
        onSecondary: Color(0xFF211400),
        onSurface: _orderInk,
        onError: Color(0xFF2D0707),
      ),
      scaffoldBackgroundColor: _orderBackground,
      canvasColor: _orderSurface,
      dividerColor: _orderBorder,
      iconTheme: const IconThemeData(color: _orderInk),
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: _orderSurface,
        foregroundColor: _orderInk,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: _orderInk,
        unselectedLabelColor: _orderMuted,
        indicatorColor: _orderAccent,
      ),
      cardTheme: const CardThemeData(
        color: _orderSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          side: BorderSide(color: _orderBorder),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: _orderInk,
        textColor: _orderInk,
        titleTextStyle: TextStyle(color: _orderInk, fontSize: 16),
        subtitleTextStyle: TextStyle(color: _orderMuted, fontSize: 14),
      ),
      inputDecorationTheme: const InputDecorationThemeData(
        filled: true,
        fillColor: _orderField,
        labelStyle: TextStyle(color: _orderMuted),
        hintStyle: TextStyle(color: _orderMuted),
        prefixIconColor: _orderMuted,
        border: OutlineInputBorder(),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: _orderBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: _orderAccent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _orderAccent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _orderBorder,
          disabledForegroundColor: _orderMuted,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _orderAccent,
          disabledForegroundColor: _orderMuted,
          side: const BorderSide(color: _orderAccent),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: _orderSurface,
        contentTextStyle: TextStyle(color: _orderInk),
        actionTextColor: _orderAccent,
      ),
    );
  }

  Widget _buildExistingOrderChoice(_CommercialOrderSnapshot snapshot) {
    final orders = snapshot.existingOrders;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  orders.length == 1
                      ? 'Tiene un pedido existente'
                      : 'Pedidos del cliente',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ...orders.map(
                  (order) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _existingOrderTile(snapshot, order),
                  ),
                ),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _loadCommercialData(
                          portfolioCode: snapshot.selectedPortfolioCode,
                          createNewOrder: true,
                        ),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('CREAR NUEVO PEDIDO'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _existingOrderTile(
    _CommercialOrderSnapshot snapshot,
    ExistingOrderLoadResult order,
  ) {
    final total = order.persistedTotal;
    final date = order.operationDate?.toIso8601String().substring(0, 10);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ListTile(
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text('FROG: ${order.reference}'),
        subtitle: Text(
          [
            if (date != null) date,
            '${order.lines.length} lineas',
            if (total != null) 'Total: ${_moneyWithCurrency(total)}',
          ].join('   '),
        ),
        trailing: FilledButton(
          onPressed: _loading
              ? null
              : () => _loadCommercialData(
                  portfolioCode: snapshot.selectedPortfolioCode,
                  existingOrderIdentity: order.identity,
                ),
          child: const Text('MODIFICAR'),
        ),
      ),
    );
  }

  Widget _errorCard(String error) {
    return Card(
      color: _orderWarningSurface,
      child: ListTile(
        leading: const Icon(Icons.error_outline, color: _orderWarningInk),
        title: const Text('No se pudo continuar'),
        subtitle: Text(error, style: const TextStyle(color: _orderWarningInk)),
      ),
    );
  }

  Widget _orderHeader(_CommercialOrderSnapshot snapshot) {
    final identity = snapshot.identity;
    final persistedOrder = _controller?.draft.header.persistedOrder;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              identity.businessName.isEmpty
                  ? 'Cliente seleccionado'
                  : identity.businessName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _inlineBadge('FROG: ${identity.route}'),
                _inlineBadge(identity.clientCode),
                _inlineBadge(identity.addressCode),
                if (persistedOrder != null)
                  _inlineBadge(
                    'Editando ${persistedOrder.orderSeries}-${persistedOrder.orderFolio}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsTab(_CommercialOrderSnapshot snapshot) {
    final products = _filteredProducts(snapshot);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        _productFilterCard(snapshot),
        const SizedBox(height: 12),
        if (products.isEmpty)
          _statusCard(
            title: 'Productos',
            message: 'No hay productos para el filtro actual.',
          )
        else
          ...products.map(
            (product) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _productRow(product),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          'Productos: ${products.length}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildCaptureTab(_CommercialOrderSnapshot snapshot) {
    final resolvedProduct = _findProductRowByCode(
      snapshot,
      _captureCodeController.text,
    );
    final pieceOptions = _pieceOptionsForProduct(resolvedProduct);
    final selectedPieces = _selectedPiecesValue(pieceOptions);
    final comboOptions = _comboCandidatesForProduct(snapshot, resolvedProduct);
    final selectedCombo =
        comboOptions.any((combo) {
          return combo.folio == _selectedComboFolio;
        })
        ? _selectedComboFolio
        : '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Código de producto',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        focusNode: _captureCodeFocus,
                        controller: _captureCodeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: '',
                        ),
                        onChanged: (_) {
                          setState(() {
                            _selectedComboFolio = '';
                          });
                        },
                        onSubmitted: (_) {
                          _captureBoxesFocus.requestFocus();
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Producto',
                        ),
                        child: Text(
                          resolvedProduct == null
                              ? 'Producto no resuelto'
                              : resolvedProduct.productName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        focusNode: _captureBoxesFocus,
                        controller: _captureBoxesController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Cajas',
                        ),
                        onSubmitted: (_) => _commitCapture(snapshot),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: selectedPieces,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Piezas',
                        ),
                        items: pieceOptions
                            .map((pieces) {
                              return DropdownMenuItem<int>(
                                value: pieces,
                                child: Text(pieces.toString()),
                              );
                            })
                            .toList(growable: false),
                        onChanged: (value) {
                          setState(() {
                            _capturePiecesController.text = (value ?? 0)
                                .toString();
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedCombo,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Combo',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('Sin combo'),
                    ),
                    ...comboOptions.map((combo) {
                      return DropdownMenuItem<String>(
                        value: combo.folio,
                        child: Text(
                          combo.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: resolvedProduct == null
                      ? null
                      : (value) {
                          setState(() {
                            _selectedComboFolio = value ?? '';
                          });
                        },
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : () => _commitCapture(snapshot),
                  icon: const Icon(Icons.check),
                  label: const Text('LISTO'),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _statusCard(title: 'Captura', message: _error!),
        ],
      ],
    );
  }

  Widget _buildDetailTab(_CommercialOrderSnapshot snapshot) {
    final controller = _controller;
    final calculated = controller?.calculatedOrder;
    final lines = controller?.draft.lines ?? const [];
    final totals = calculated?.totals;
    final isEditing = controller?.draft.header.isEditingPersistedOrder ?? false;
    final canRegister =
        !_loading &&
        lines.isNotEmpty &&
        controller?.persistenceState != PersistenceState.saved &&
        controller?.persistenceState != PersistenceState.saving;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Resumen del pedido',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _summaryRow('Subtotal', _money(totals?.subtotal)),
                _summaryRow('Descuento', _money(totals?.discounts)),
                _summaryRow('Impuestos', _money(totals?.taxes)),
                const Divider(height: 24),
                _summaryRow('Total', _money(totals?.total), emphasized: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (lines.isEmpty)
          _statusCard(title: 'Productos', message: 'Sin productos capturados.')
        else
          ...lines.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _detailLine(
                line,
                _calculatedLineForDraftLine(calculated, line),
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
                  'Observaciones',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _observationsController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Observacion de entrega',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (calculated != null && calculated.validationMessages.isNotEmpty) ...[
          const SizedBox(height: 12),
          ...calculated.validationMessages.map(
            (message) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(message, style: const TextStyle(color: _orderError)),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loading
                    ? null
                    : () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                icon: const Icon(Icons.arrow_back),
                label: const Text('VOLVER'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: canRegister ? _saveOrder : null,
                icon: const Icon(Icons.check),
                label: Text(isEditing ? 'GUARDAR' : 'REGISTRAR'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _saveOrder() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    OrderCaptureSaveResult? result;
    try {
      final deliveryObservation = _observationsController.text;
      result = await _controller!.save(
        deliveryObservation: deliveryObservation,
      );
      if (!mounted) return;
      final savedOrder = _controller?.calculatedOrder;
      final databasePath = _snapshot?.databasePath;
      final ticket = savedOrder == null || databasePath == null
          ? null
          : await const OrderTicketDataService().load(
              databasePath: databasePath,
              reference: result.reference,
              calculatedOrder: savedOrder,
              deliveryObservation: deliveryObservation,
            );
      if (!mounted) return;
      final wasEditing =
          _controller?.draft.header.isEditingPersistedOrder ?? false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pedido ${result.reference.orderSeries}-${result.reference.orderFolio} ${wasEditing ? 'actualizado' : 'registrado'}.',
          ),
        ),
      );
      setState(() {
        _loading = false;
      });
      if (ticket != null) {
        final ticketPrinted = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => OrderTicketScreen(ticket: ticket)),
        );
        if (ticketPrinted == true && mounted) {
          Navigator.of(context).pop(true);
        }
      }
    } catch (error) {
      if (result == null) {
        _error = 'No se pudo guardar: $error';
      } else {
        _error =
            'Pedido ${result.reference.orderSeries}-${result.reference.orderFolio} guardado, pero no se pudo cargar el ticket: $error';
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Widget _productFilterCard(_CommercialOrderSnapshot snapshot) {
    final options = _filterValues(snapshot, _selectedProductFilterKind);
    final displayValue = _selectedProductFilterKind == _ProductFilterKind.all
        ? 'Todos'
        : (_selectedProductFilterValue ??
              (options.isNotEmpty ? options.first : null));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Prioritario',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<_ProductFilterKind>(
                    value: _selectedProductFilterKind,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Filtro',
                    ),
                    items: _productFilterKinds
                        .map(
                          (kind) => DropdownMenuItem(
                            value: kind,
                            child: Text(kind.label),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      setState(() {
                        _selectedProductFilterKind =
                            value ?? _ProductFilterKind.all;
                        _selectedProductFilterValue = null;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: displayValue,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Valor',
                    ),
                    items:
                        (_selectedProductFilterKind == _ProductFilterKind.all
                                ? const ['Todos']
                                : options.isEmpty
                                ? const ['Sin valores']
                                : options)
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(value),
                              ),
                            )
                            .toList(growable: false),
                    onChanged:
                        _selectedProductFilterKind == _ProductFilterKind.all
                        ? null
                        : (value) {
                            setState(() {
                              _selectedProductFilterValue = value;
                            });
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Buscar producto',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<_QuantityMode>(
              value: _selectedQuantityMode,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Modo de captura',
              ),
              items: _QuantityMode.values
                  .map(
                    (mode) =>
                        DropdownMenuItem(value: mode, child: Text(mode.label)),
                  )
                  .toList(growable: false),
              onChanged: (value) {
                setState(() {
                  _selectedQuantityMode = value ?? _QuantityMode.oneUnit;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  List<_CommercialProductRow> _filteredProducts(
    _CommercialOrderSnapshot snapshot,
  ) {
    final search = _searchController.text.trim().toLowerCase();
    final filterValue = _selectedProductFilterValue?.trim().toLowerCase() ?? '';

    return snapshot.products
        .where((product) {
          final facet = _productFacetValue(
            product,
            _selectedProductFilterKind,
          ).toLowerCase();
          final matchesFilter =
              _selectedProductFilterKind == _ProductFilterKind.all ||
              (filterValue.isNotEmpty && facet == filterValue);
          final matchesSearch =
              search.isEmpty ||
              product.productName.toLowerCase().contains(search) ||
              product.productCode.toLowerCase().contains(search);
          return matchesFilter && matchesSearch;
        })
        .toList(growable: false);
  }

  Widget _productRow(_CommercialProductRow product) {
    final controller = _controller;
    final line = controller == null
        ? null
        : _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
          );

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 54,
              child: IconButton(
                onPressed: _loading
                    ? null
                    : () => _adjustProductQuantity(
                        product.source,
                        decrease: true,
                      ),
                icon: const Icon(Icons.remove),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.productName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(product.productCode),
                  const SizedBox(height: 4),
                  Text(
                    line == null
                        ? '0 CAJ - 0 PZA'
                        : '${_formatQuantity(line.unitQuantity)} CAJ - ${line.pieceQuantity} PZA',
                    style: const TextStyle(color: _orderAccent),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _productPrimaryPrice(product),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _selectedQuantityMode.label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            SizedBox(
              width: 54,
              child: IconButton(
                onPressed: _loading
                    ? null
                    : () => _adjustProductQuantity(
                        product.source,
                        decrease: false,
                      ),
                icon: const Icon(Icons.add),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailLine(OrderDraftLine line, CalculatedOrderLine? calculatedLine) {
    final effectiveUnitPrice = _effectiveUnitPrice(calculatedLine);
    final effectiveLineTotal = calculatedLine?.netTotal;
    final appliedComboFolio = OrderDraftLine.normalizeComboFolio(
      calculatedLine?.comboFolio,
    );

    return Card(
      child: ListTile(
        leading: const Icon(Icons.inventory_2_outlined),
        title: Text(
          '${line.productCode}  ${line.productName}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_formatQuantity(line.unitQuantity)} CAJ / ${line.pieceQuantity} PZA',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text('${_moneyWithCurrency(effectiveUnitPrice)} c/u'),
                const SizedBox(width: 12),
                Text('Total: ${_moneyWithCurrency(effectiveLineTotal)}'),
              ],
            ),
            if (appliedComboFolio != null) Text('Combo: $appliedComboFolio'),
          ],
        ),
        trailing: IconButton(
          tooltip: 'Eliminar',
          onPressed: _loading ? null : () => _removeLine(line),
          icon: const Icon(Icons.delete_outline),
        ),
      ),
    );
  }

  CalculatedOrderLine? _calculatedLineForDraftLine(
    CalculatedOrder? calculated,
    OrderDraftLine draftLine,
  ) {
    if (calculated == null) return null;
    for (final line in calculated.lines) {
      if (identical(line.draftLine, draftLine)) return line;
    }
    for (final line in calculated.lines) {
      if (line.draftLine.hasSameCommercialIdentity(draftLine)) return line;
    }
    return null;
  }

  num? _effectiveUnitPrice(CalculatedOrderLine? line) {
    if (line == null || line.quantity.effectiveQuantity == 0) return null;
    return line.netTotal / line.quantity.effectiveQuantity;
  }

  Widget _summaryRow(String label, String value, {bool emphasized = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
              fontSize: emphasized ? 18 : 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _inlineBadge(String text) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _orderBadgeSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(text, style: const TextStyle(color: _orderInk)),
      ),
    );
  }

  String _productPrimaryPrice(_CommercialProductRow product) {
    for (final price in product.prices) {
      if (price.price != null) {
        return '\$${price.price!.toStringAsFixed(2)}';
      }
    }
    return 'N/D';
  }

  String _productFacetValue(
    _CommercialProductRow product,
    _ProductFilterKind kind,
  ) {
    final fields = product.source.product.fields;
    switch (kind) {
      case _ProductFilterKind.all:
        return 'Todos';
      case _ProductFilterKind.brand:
        return _fieldText(fields, const [
          'PROMAR_CODIGO_K',
          'PRODUC_MARCA',
          'MARCA',
        ]);
      case _ProductFilterKind.presentation:
        return _fieldText(fields, const [
          'PROPRE_CODIGO_K',
          'PRODUC_PRESENTACION',
          'PRESENTACION',
        ]);
      case _ProductFilterKind.manufacturer:
        return _fieldText(fields, const ['PROFTE_CODIGO_K', 'FABRICANTE']);
      case _ProductFilterKind.line:
        return _fieldText(fields, const ['PROLNA_CODIGO_K', 'LINEA']);
    }
  }

  List<String> _filterValues(
    _CommercialOrderSnapshot snapshot,
    _ProductFilterKind kind,
  ) {
    if (kind == _ProductFilterKind.all) {
      return const ['Todos'];
    }

    final values =
        snapshot.products
            .map((product) => _productFacetValue(product, kind))
            .where((value) => value.trim().isNotEmpty)
            .toSet()
            .toList(growable: false)
          ..sort();
    return values;
  }

  String _fieldText(Map<String, Object?> fields, List<String> keys) {
    for (final key in keys) {
      final value = fields[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) {
        return value;
      }
    }
    return 'N/D';
  }

  List<int> _pieceOptionsForProduct(_CommercialProductRow? product) {
    final piecesPerUnit = product == null || product.source.multiples.isEmpty
        ? 1
        : product.source.multiples.first.piecesPerUnit?.toInt() ?? 1;
    final limit = piecesPerUnit <= 1 ? 1 : piecesPerUnit;
    return List<int>.generate(limit, (index) => index);
  }

  int _selectedPiecesValue(List<int> options) {
    final selected = int.tryParse(_capturePiecesController.text.trim()) ?? 0;
    if (options.contains(selected)) return selected;
    return 0;
  }

  List<ComboCandidate> _comboCandidatesForProduct(
    _CommercialOrderSnapshot snapshot,
    _CommercialProductRow? product,
  ) {
    if (product == null) return const [];
    final normalized = const ProductCodeNormalizer().normalize(
      product.productCode,
    );
    final candidates = <ComboCandidate>[];
    final seenFolios = <String>{};
    for (final candidate in snapshot.comboCandidates) {
      if (candidate.productCode != product.productCode &&
          candidate.productCode != normalized.baseCode) {
        continue;
      }
      if (!seenFolios.add(candidate.folio)) continue;
      candidates.add(candidate);
    }
    return candidates;
  }

  _CommercialProductRow? _findProductRowByCode(
    _CommercialOrderSnapshot snapshot,
    String code,
  ) {
    final normalized = code.trim();
    if (normalized.isEmpty) return null;

    for (final product in snapshot.products) {
      if (product.productCode == normalized) {
        return product;
      }
    }
    return null;
  }

  OrderDraftLine? _lineForProduct({
    required String productCode,
    required String baseProductCode,
    String? comboFolio,
  }) {
    final controller = _controller;
    if (controller == null) return null;
    final lookupProductCode = productCode.trim().isNotEmpty
        ? productCode.trim()
        : baseProductCode.trim();
    final normalizedComboFolio =
        OrderDraftLine.normalizeComboFolio(comboFolio) ?? '';
    for (final line in controller.draft.lines) {
      if (line.normalizedComboFolio != normalizedComboFolio) {
        continue;
      }
      if (line.productCode == lookupProductCode) {
        return line;
      }
    }
    return null;
  }

  Future<void> _adjustProductQuantity(
    AvailableProduct product, {
    required bool decrease,
  }) async {
    final quantityMode = _selectedQuantityMode;
    final controller = _controller;
    if (controller == null) return;

    final line = _lineForProduct(
      productCode: product.productCode,
      baseProductCode: product.productCode,
    );
    final unitSteps = quantityMode == _QuantityMode.oneTen ? 10 : 1;
    final pieceSteps = quantityMode == _QuantityMode.oneFraction ? 1 : 0;

    await _changeLine(() async {
      if (decrease) {
        if (quantityMode == _QuantityMode.oneFraction) {
          for (var i = 0; i < pieceSteps; i++) {
            final currentLine = _lineForProduct(
              productCode: product.productCode,
              baseProductCode: product.productCode,
            );
            if (currentLine == null) break;
            await controller.decrementPieces(currentLine);
          }
          return;
        }

        for (var i = 0; i < unitSteps; i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
          );
          if (currentLine == null) break;
          await controller.decrementUnit(currentLine);
        }
        return;
      }

      if (line == null) {
        await controller.addOrIncrementProduct(product);
        final extraUnits = quantityMode == _QuantityMode.oneFraction
            ? 0
            : unitSteps - 1;
        for (var i = 0; i < extraUnits; i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
          );
          if (currentLine == null) break;
          await controller.incrementUnit(currentLine);
        }
        for (var i = 0; i < pieceSteps; i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
          );
          if (currentLine == null) break;
          await controller.incrementPieces(currentLine);
        }
        if (quantityMode == _QuantityMode.oneFraction) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
          );
          if (currentLine != null) {
            await controller.decrementUnit(currentLine);
          }
        }
        return;
      }

      if (quantityMode == _QuantityMode.oneFraction) {
        for (var i = 0; i < pieceSteps; i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
          );
          if (currentLine == null) break;
          await controller.incrementPieces(currentLine);
        }
        return;
      }

      for (var i = 0; i < unitSteps; i++) {
        final currentLine = _lineForProduct(
          productCode: product.productCode,
          baseProductCode: product.productCode,
        );
        if (currentLine == null) break;
        await controller.incrementUnit(currentLine);
      }
    });
  }

  Future<void> _commitCapture(_CommercialOrderSnapshot snapshot) async {
    final productCode = _captureCodeController.text.trim();
    final boxes = int.tryParse(_captureBoxesController.text.trim()) ?? 0;
    final comboFolio = OrderDraftLine.normalizeComboFolio(_selectedComboFolio);
    final product = _findProductRowByCode(snapshot, productCode);

    if (product == null) {
      setState(() {
        _error = 'No se encontro el producto $productCode.';
      });
      return;
    }

    final pieces = _selectedPiecesValue(_pieceOptionsForProduct(product));

    await _changeLine(() async {
      final controller = _controller;
      if (controller == null) return;

      OrderDraftLine? line = _lineForProduct(
        productCode: product.productCode,
        baseProductCode: product.productCode,
        comboFolio: comboFolio,
      );
      if (line == null) {
        await controller.addOrIncrementProduct(
          product.source,
          comboFolio: comboFolio,
        );
        line = _lineForProduct(
          productCode: product.productCode,
          baseProductCode: product.productCode,
          comboFolio: comboFolio,
        );
        if (line != null && boxes <= 0 && pieces > 0) {
          await controller.incrementPieces(line);
          line = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
            comboFolio: comboFolio,
          );
        }
      }

      if (line == null) return;

      final desiredUnits = boxes < 0 ? 0 : boxes;
      final desiredPieces = pieces < 0 ? 0 : pieces;
      final currentUnits = line.unitQuantity.toInt();
      final currentPieces = line.pieceQuantity;

      final unitDelta = desiredUnits - currentUnits;
      final pieceDelta = desiredPieces - currentPieces;

      if (unitDelta > 0) {
        for (var i = 0; i < unitDelta; i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
            comboFolio: comboFolio,
          );
          if (currentLine == null) break;
          await controller.incrementUnit(currentLine);
        }
      } else if (unitDelta < 0) {
        for (var i = 0; i < unitDelta.abs(); i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
            comboFolio: comboFolio,
          );
          if (currentLine == null) break;
          await controller.decrementUnit(currentLine);
        }
      }

      line = _lineForProduct(
        productCode: product.productCode,
        baseProductCode: product.productCode,
        comboFolio: comboFolio,
      );
      if (line == null) return;

      if (pieceDelta > 0) {
        for (var i = 0; i < pieceDelta; i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
            comboFolio: comboFolio,
          );
          if (currentLine == null) break;
          await controller.incrementPieces(currentLine);
        }
      } else if (pieceDelta < 0) {
        for (var i = 0; i < pieceDelta.abs(); i++) {
          final currentLine = _lineForProduct(
            productCode: product.productCode,
            baseProductCode: product.productCode,
            comboFolio: comboFolio,
          );
          if (currentLine == null) break;
          await controller.decrementPieces(currentLine);
        }
      }
    });

    if (!mounted) return;
    final captureSucceeded = _error == null;
    setState(() {
      _captureCodeController.clear();
      _captureBoxesController.text = '0';
      _capturePiecesController.text = '0';
      _selectedComboFolio = '';
    });
    if (captureSucceeded) {
      _requestCaptureCodeFocus();
    }
  }

  void _requestCaptureCodeFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _captureCodeFocus.requestFocus();
    });
  }

  Future<void> _changeLine(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      _error = 'No se pudo recalcular: $error';
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _removeLine(OrderDraftLine line) async {
    await _changeLine(() => _controller!.removeLine(line));
  }

  String _money(num? value) {
    if (value == null) return 'N/D';
    return value.toStringAsFixed(2);
  }

  String _moneyWithCurrency(num? value) {
    if (value == null) return 'N/D';
    return '\$${_formatDecimalWithThousands(value)}';
  }

  String _formatDecimalWithThousands(num value) {
    final fixed = value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final whole = parts.first;
    final decimal = parts.length > 1 ? parts[1] : '00';
    final buffer = StringBuffer();
    for (var index = 0; index < whole.length; index++) {
      final remaining = whole.length - index;
      buffer.write(whole[index]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(',');
      }
    }
    return '${buffer.toString()}.$decimal';
  }

  String _formatQuantity(num quantity) {
    if (quantity == quantity.truncateToDouble()) {
      return quantity.toStringAsFixed(0);
    }
    return quantity.toString();
  }

  Widget _statusCard({required String title, required String message}) {
    return Card(
      child: ListTile(title: Text(title), subtitle: Text(message)),
    );
  }
}

enum _ProductFilterKind { all, brand, presentation, manufacturer, line }

enum _QuantityMode { oneUnit, oneTen, oneFraction }

extension on _ProductFilterKind {
  String get label {
    switch (this) {
      case _ProductFilterKind.all:
        return 'Todos';
      case _ProductFilterKind.brand:
        return 'Marca';
      case _ProductFilterKind.presentation:
        return 'Presentación';
      case _ProductFilterKind.manufacturer:
        return 'Fabricante';
      case _ProductFilterKind.line:
        return 'Línea';
    }
  }
}

extension on _QuantityMode {
  String get label {
    switch (this) {
      case _QuantityMode.oneUnit:
        return '1 unidad';
      case _QuantityMode.oneTen:
        return '10 unidades';
      case _QuantityMode.oneFraction:
        return '1 fracción';
    }
  }
}

class _ResolvedCommercialIdentity {
  final int route;
  final int? frequency;
  final String routeCode;
  final String mobilePin;
  final String clientCode;
  final String addressCode;
  final String businessName;
  final String mobilePinSource;

  const _ResolvedCommercialIdentity({
    required this.route,
    required this.frequency,
    required this.routeCode,
    required this.mobilePin,
    required this.clientCode,
    required this.addressCode,
    required this.businessName,
    required this.mobilePinSource,
  });

  String get expectedFileName {
    return CommercialDatabaseLocator.buildExpectedFileName(
      mobilePin: mobilePin,
      routeCode: routeCode,
    );
  }
}

class _CommercialOrderSnapshot {
  final _ResolvedCommercialIdentity identity;
  final String? databasePath;
  final CommercialContext? context;
  final List<String> portfolioOptions;
  final String? selectedPortfolioCode;
  final List<_CommercialProductRow> products;
  final List<ComboCandidate> comboCandidates;
  final List<ExistingOrderLoadResult> existingOrders;
  final String productStatus;
  final String? productFailureReason;

  const _CommercialOrderSnapshot({
    required this.identity,
    required this.databasePath,
    required this.context,
    required this.portfolioOptions,
    required this.selectedPortfolioCode,
    required this.products,
    this.comboCandidates = const [],
    this.existingOrders = const [],
    required this.productStatus,
    required this.productFailureReason,
  });
}

class _CommercialProductRow {
  final AvailableProduct source;
  final String productCode;
  final String productName;
  final List<_CommercialPriceRow> prices;

  const _CommercialProductRow({
    required this.source,
    required this.productCode,
    required this.productName,
    required this.prices,
  });
}

class _CommercialPriceRow {
  final String unitCode;
  final num? multiplier;
  final String priceStatus;
  final num? price;
  final Object? aiDiFlag;
  final bool? includesTaxes;
  final String? startDate;
  final String? endDate;
  final String? failureReason;

  const _CommercialPriceRow({
    required this.unitCode,
    required this.multiplier,
    required this.priceStatus,
    required this.price,
    required this.aiDiFlag,
    required this.includesTaxes,
    required this.startDate,
    required this.endDate,
    required this.failureReason,
  });
}
