import 'dart:io';

import 'package:flutter/material.dart';

import '../models/order_capture.dart';
import '../services/order_persistence_gateway.dart';
import '../services/order_ticket_service.dart';

class OrderTicketScreen extends StatefulWidget {
  final PersistedOrderReference reference;
  final CalculatedOrder order;
  final Map<String, dynamic> client;
  final String deliveryObservation;

  const OrderTicketScreen({
    super.key,
    required this.reference,
    required this.order,
    required this.client,
    required this.deliveryObservation,
  });

  @override
  State<OrderTicketScreen> createState() => _OrderTicketScreenState();
}

class _OrderTicketScreenState extends State<OrderTicketScreen> {
  static const Color blue = Color(0xFF082B7C);
  static const Color green = Color(0xFF187227);
  static const Color ink = Color(0xFF111111);
  static const Color muted = Color(0xFF555555);
  static const Color line = Color(0xFFD8DDE6);
  static const Color paper = Color(0xFFFFFFFF);
  static const Color page = Color(0xFFF4F6FA);

  final OrderTicketService _ticketService = OrderTicketService();
  bool _printing = false;
  String? _message;

  Future<void> _printPdf() async {
    await _withTicketFile((file) async {
      await _ticketService.printTicket(
        file,
        jobName:
            'Pedido ${widget.reference.orderSeries}-${widget.reference.orderFolio}',
      );
    });
  }

  Future<void> _withTicketFile(Future<void> Function(File file) action) async {
    if (_printing) return;
    setState(() {
      _printing = true;
      _message = null;
    });

    try {
      final file = await _ticketService.createTicketPdf(
        reference: widget.reference,
        order: widget.order,
        client: widget.client,
        deliveryObservation: widget.deliveryObservation,
      );
      await action(file);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _printing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final observation = widget.deliveryObservation.trim();
    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        elevation: 0,
        foregroundColor: ink,
        titleSpacing: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TICKET DE PEDIDO',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            Text(
              'Vista previa antes de imprimir',
              style: TextStyle(
                color: muted,
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Imprimir ticket',
            onPressed: _printing ? null : _printPdf,
            icon: const Icon(Icons.print, color: blue),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                children: [
                  _receipt(observation),
                  if (_message != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _message!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _printing ? null : _printPdf,
                  icon: const Icon(Icons.print),
                  label: const Text(
                    'IMPRIMIR TICKET',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _receipt(String observation) {
    final header = widget.order.draft.header;
    final totals = widget.order.totals;
    final totalUnits = widget.order.lines.fold<num>(
      0,
      (sum, lineItem) => sum + lineItem.draftLine.unitQuantity,
    );
    final totalPieces = widget.order.lines.fold<int>(
      0,
      (sum, lineItem) => sum + lineItem.draftLine.pieceQuantity,
    );
    return Container(
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset('assets/app_icon.png', width: 78, height: 78),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Territorio\nAtlas',
                  style: TextStyle(
                    color: green,
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    height: 0.95,
                  ),
                ),
              ),
              const Expanded(
                flex: 2,
                child: Text(
                  'EMBOTELLADORA MEXICANA SA DE CV\n'
                  'RFC: EME800507TB3\n\n'
                  'EJE ORIENTE PONIENTE MZA 5\n'
                  'ZONA INDUSTRIAL TIZAYUCA, C.P. 43800\n'
                  'TIZAYUCA, HIDALGO',
                  style: TextStyle(fontSize: 12, height: 1.25),
                ),
              ),
            ],
          ),
          _divider(),
          Wrap(
            runSpacing: 16,
            children: [
              _fact(Icons.calendar_month, 'Fecha', _dateTime(header.openedAt)),
              _fact(Icons.person_outline, 'Empleado', ''),
              _fact(Icons.warehouse_outlined, 'Bodega', 'Tizayuca'),
              _fact(Icons.assignment_outlined, 'Operacion', 'PREVENTA'),
              _fact(Icons.route_outlined, 'Ruta', header.route?.toString() ?? ''),
              _fact(
                Icons.local_shipping_outlined,
                'Entrega',
                _date(header.deliveryDate),
              ),
            ],
          ),
          _divider(),
          _sectionTitle(Icons.person_outline, 'CLIENTE', blue),
          const SizedBox(height: 8),
          Text(
            '${header.clientCode}   ${_text(widget.client['business_name'])}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.location_on_outlined, color: blue, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _clientAddress(),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
          _divider(),
          _sectionTitle(Icons.inventory_2_outlined, 'PRODUCTOS', green),
          const SizedBox(height: 12),
          _productHeader(),
          ...widget.order.lines.map(_productRow),
          _divider(),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFB8DBBA)),
              borderRadius: BorderRadius.circular(8),
              color: const Color(0xFFF4FFF5),
            ),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: _totalBlock(
                    'TOTAL UNIDADES',
                    '${_qty(totalUnits)} CAJ / $totalPieces PZA',
                  ),
                ),
                Container(width: 1, height: 44, color: line),
                Expanded(
                  child: _totalBlock(
                    'TOTAL DEL PEDIDO',
                    _money(totals.total),
                    valueColor: green,
                  ),
                ),
              ],
            ),
          ),
          if (observation.isNotEmpty) ...[
            _divider(),
            _sectionTitle(Icons.chat_bubble_outline, 'OBSERVACIONES', blue),
            const SizedBox(height: 8),
            Text(observation, style: const TextStyle(fontSize: 13)),
          ],
          _divider(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _footerBlock(
                  Icons.phone_outlined,
                  'QUEJAS / SUGERENCIAS',
                  'TEL: (55) 5889 4200',
                ),
              ),
              Expanded(
                child: _footerBlock(
                  Icons.description_outlined,
                  'NOTA DE VENTA',
                  'CI_NOTAVENTA NotVtaCIRSA',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF8DCB90)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text('FIRMA / SELLO DEL CLIENTE'),
          ),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String label, String value) {
    return SizedBox(
      width: 170,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: blue, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: muted)),
                Text(value, style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(IconData icon, String title, Color color) {
    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 15,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _productHeader() {
    return const Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(width: 52, child: Text('CODIGO', style: _headerStyle)),
          Expanded(flex: 3, child: Text('DESCRIPCION', style: _headerStyle)),
          Expanded(child: Text('CANT.', style: _headerStyle)),
          Expanded(child: Text('P. UNIT.', style: _headerStyle)),
          Expanded(child: Text('IMPORTE', style: _headerStyle)),
        ],
      ),
    );
  }

  Widget _productRow(CalculatedOrderLine lineItem) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: line)),
      ),
      child: Row(
        children: [
          SizedBox(width: 52, child: Text(lineItem.draftLine.productCode)),
          Expanded(flex: 3, child: Text(lineItem.draftLine.productName)),
          Expanded(
            child: Text(
              '${_qty(lineItem.draftLine.unitQuantity)} / ${lineItem.draftLine.pieceQuantity}',
            ),
          ),
          Expanded(child: Text(_money(lineItem.price.listPrice))),
          Expanded(child: Text(_money(lineItem.netTotal))),
        ],
      ),
    );
  }

  Widget _totalBlock(String label, String value, {Color valueColor = ink}) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: green,
            fontSize: 12,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: valueColor,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _footerBlock(IconData icon, String title, String detail) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: blue),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(detail),
            ],
          ),
        ),
      ],
    );
  }

  Widget _divider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Divider(color: line, height: 1),
    );
  }

  String _clientAddress() {
    for (final key in ['address', 'street', 'business_address']) {
      final value = _text(widget.client[key]);
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  String _date(DateTime value) {
    return value.toIso8601String().substring(0, 10);
  }

  String _dateTime(DateTime value) {
    return value.toIso8601String().replaceFirst('T', ' ').substring(0, 19);
  }

  String _money(num value) {
    return '\$${value.toStringAsFixed(2)}';
  }

  String _qty(num value) {
    if (value == value.truncateToDouble()) return value.toStringAsFixed(0);
    return value.toString();
  }

  String _text(Object? value) {
    return value?.toString().trim() ?? '';
  }
}

const TextStyle _headerStyle = TextStyle(
  color: _OrderTicketScreenState.green,
  fontSize: 11,
  fontWeight: FontWeight.w900,
);
