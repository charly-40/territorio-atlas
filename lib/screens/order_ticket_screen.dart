import 'dart:io';

import 'package:flutter/material.dart';

import '../models/order_capture.dart';
import '../models/order_ticket.dart';
import '../services/order_ticket_service.dart';

class OrderTicketScreen extends StatefulWidget {
  final OrderTicketData ticket;

  const OrderTicketScreen({
    super.key,
    required this.ticket,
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
    TicketPrintResult? printResult;
    await _withTicketFile((file) async {
      printResult = await _ticketService.printTicket(
        file,
        jobName:
            'Pedido ${widget.ticket.reference.orderSeries}-${widget.ticket.reference.orderFolio}',
      );
    });
    if (!mounted || printResult != TicketPrintResult.completed) return;

    final continueToTracking = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('¿Se imprimió correctamente?'),
          content: const Text(
            'Verifica que el ticket haya salido físicamente de la impresora.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('NO, REINTENTAR'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('SÍ, CONTINUAR'),
            ),
          ],
        );
      },
    );
    if (continueToTracking == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _withTicketFile(Future<void> Function(File file) action) async {
    if (_printing) return;
    setState(() {
      _printing = true;
      _message = null;
    });

    try {
      final file = await _ticketService.createTicketPdf(
        ticket: widget.ticket,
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
    final observation = widget.ticket.deliveryObservation.trim();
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
    final ticket = widget.ticket;
    final totals = ticket.order.totals;
    final totalUnits = ticket.order.lines.fold<num>(
      0,
      (sum, lineItem) => sum + lineItem.draftLine.unitQuantity,
    );
    final totalPieces = ticket.order.lines.fold<int>(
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
              Expanded(
                child: Text(
                  '${ticket.companyName}\n'
                  'RFC: ${ticket.companyRfc}\n'
                  '${ticket.companyAddress}',
                  style: const TextStyle(fontSize: 12, height: 1.25),
                ),
              ),
            ],
          ),
          _divider(),
          Wrap(
            runSpacing: 16,
            children: [
              _fact(
                Icons.calendar_month,
                'Fecha de preventa',
                ticket.presaleDate,
              ),
              _fact(Icons.person_outline, 'Empleado', ticket.employeeName),
              _fact(
                Icons.local_shipping_outlined,
                'Fecha de entrega',
                ticket.deliveryDate,
              ),
              _fact(Icons.alt_route, 'Ruta', ticket.routeCode),
            ],
          ),
          _divider(),
          _sectionTitle(Icons.person_outline, 'CLIENTE', blue),
          const SizedBox(height: 8),
          Text(
            '${ticket.clientCode}   ${ticket.businessName}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (ticket.clientName.isNotEmpty) ...[
            Text(
              'Nombre: ${ticket.clientName}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
          ],
          if (ticket.clientAddress.isNotEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_outlined, color: blue, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Domicilio: ${ticket.clientAddress}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          _divider(),
          _sectionTitle(Icons.inventory_2_outlined, 'PRODUCTOS', green),
          const SizedBox(height: 12),
          _productHeader(),
          ...ticket.order.lines.map(_productRow),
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
            _sectionTitle(
              Icons.chat_bubble_outline,
              'OBSERVACIONES DE ENTREGA',
              blue,
            ),
            const SizedBox(height: 8),
            Text(observation, style: const TextStyle(fontSize: 13)),
          ],
          _divider(),
          _footerBlock(
            Icons.phone_outlined,
            'Quejas o aclaraciones:',
            OrderTicketData.complaintPhoneDisplay,
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'Gracias por su preferencia',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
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

  String _money(num value) {
    return '\$${value.toStringAsFixed(2)}';
  }

  String _qty(num value) {
    if (value == value.truncateToDouble()) return value.toStringAsFixed(0);
    return value.toString();
  }
}

const TextStyle _headerStyle = TextStyle(
  color: _OrderTicketScreenState.green,
  fontSize: 11,
  fontWeight: FontWeight.w900,
);
