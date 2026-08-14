import 'package:flutter/material.dart';

import '../controllers/phone_directory_controller.dart';
import '../export/export_helper.dart';
import '../services/phone_directory_service.dart';

class PhoneDirectoryScreen extends StatefulWidget {
  const PhoneDirectoryScreen({super.key});

  @override
  State<PhoneDirectoryScreen> createState() => _PhoneDirectoryScreenState();
}

class _PhoneDirectoryScreenState extends State<PhoneDirectoryScreen> {
  final PhoneDirectoryService _service = PhoneDirectoryService();
  bool _busy = false;

  Future<void> _run({
    required Future<PhoneDirectoryResult> Function() action,
    required String Function(PhoneDirectoryResult result) formatResult,
  }) async {
    if (_busy) return;

    setState(() {
      _busy = true;
    });

    try {
      final result = await action();
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Directorio telefónico'),
          content: Text(formatResult(result)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Directorio telefónico'),
          content: Text('Error: $error'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFF3F8),
      appBar: AppBar(
        title: const Text('Directorio telefónico'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _PhoneDirectoryActionCard(
            icon: Icons.contacts_outlined,
            title: 'Crear / actualizar directorio',
            subtitle:
                'Guarda teléfonos actuales por clave FROG y conserva los ya existentes.',
            busy: _busy,
            onTap: () => _run(
              action: _service.createOrUpdateDirectory,
              formatResult: (result) => result.formatForDirectoryUpdate(),
            ),
          ),
          const SizedBox(height: 16),
          _PhoneDirectoryActionCard(
            icon: Icons.restore_outlined,
            title: 'Importar directorio',
            subtitle:
                'Restaura teléfonos guardados sin sobrescribir conflictos.',
            busy: _busy,
            onTap: () => _run(
              action: _service.importDirectoryToClients,
              formatResult: (result) => result.formatForImport(),
            ),
          ),
          const SizedBox(height: 16),
          _PhoneDirectoryActionCard(
            icon: Icons.contact_page_outlined,
            title: 'Ver / compartir directorio',
            subtitle:
                'Consulta, busca y comparte el directorio telefónico operativo.',
            busy: _busy,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PhoneDirectoryViewerScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class PhoneDirectoryViewerScreen extends StatefulWidget {
  const PhoneDirectoryViewerScreen({super.key});

  @override
  State<PhoneDirectoryViewerScreen> createState() =>
      _PhoneDirectoryViewerScreenState();
}

class _PhoneDirectoryViewerScreenState
    extends State<PhoneDirectoryViewerScreen> {
  late final PhoneDirectoryController _controller;

  @override
  void initState() {
    super.initState();
    _controller = PhoneDirectoryController()..addListener(_onChanged);
    _controller.load();
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _shareDirectory() async {
    final format = await showModalBottomSheet<PhoneDirectoryExportFormat>(
      context: context,
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: PhoneDirectoryExportFormat.values.map((format) {
              return ListTile(
                leading: Icon(_formatIcon(format)),
                title: Text(format.label),
                onTap: () => Navigator.pop(context, format),
              );
            }).toList(),
          ),
        );
      },
    );

    if (!mounted || format == null) return;

    try {
      final file = await _controller.export(format);
      if (!mounted) return;
      await ExportHelper.openOrShare(context, file);
    } catch (error) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Directorio telefónico'),
          content: Text('Error: $error'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    }
  }

  IconData _formatIcon(PhoneDirectoryExportFormat format) {
    switch (format) {
      case PhoneDirectoryExportFormat.pdf:
        return Icons.picture_as_pdf_outlined;
      case PhoneDirectoryExportFormat.txt:
        return Icons.description_outlined;
      case PhoneDirectoryExportFormat.csv:
        return Icons.table_rows_outlined;
      case PhoneDirectoryExportFormat.xlsx:
        return Icons.grid_on_outlined;
    }
  }

  Future<void> _editEntry(PhoneDirectoryEntry entry) async {
    final result = await showDialog<PhoneDirectoryEditResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _PhoneDirectoryEditDialog(entry: entry, controller: _controller),
    );

    if (!mounted || result == null) return;

    final message = result.changed
        ? 'Cliente actualizado. Campos: ${result.clientFieldsChanged}. Directorio: ${result.phoneDirectoryUpdated ? 'actualizado' : 'sin cambio'}.'
        : 'No hubo cambios para guardar.';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.phoneConflictDetected
              ? '$message Conflicto de teléfono detectado.'
              : message,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _controller.visibleEntries;

    return Scaffold(
      backgroundColor: const Color(0xFFEFF3F8),
      appBar: AppBar(
        title: const Text('Directorio telefónico'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
        actions: [
          IconButton(
            tooltip: 'Compartir directorio',
            onPressed: _controller.exporting || _controller.entries.isEmpty
                ? null
                : _shareDirectory,
            icon: _controller.exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.ios_share_outlined),
          ),
        ],
      ),
      body: _controller.loading
          ? const Center(child: CircularProgressIndicator())
          : _controller.entries.isEmpty
          ? const _PhoneDirectoryEmptyState()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${visible.length} de ${_controller.entries.length} registros',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        decoration: InputDecoration(
                          hintText:
                              'Buscar por negocio, cliente, ID FROG, sucursal o teléfono',
                          prefixIcon: const Icon(Icons.search),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: _controller.setQuery,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    itemBuilder: (_, index) {
                      return _PhoneDirectoryEntryCard(
                        entry: visible[index],
                        onDoubleTap: () => _editEntry(visible[index]),
                      );
                    },
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemCount: visible.length,
                  ),
                ),
              ],
            ),
    );
  }
}

class _PhoneDirectoryEmptyState extends StatelessWidget {
  const _PhoneDirectoryEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.contact_page_outlined, size: 46, color: Colors.black45),
            SizedBox(height: 14),
            Text(
              'El directorio está vacío',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 8),
            Text(
              'Primero utiliza Crear / actualizar directorio.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhoneDirectoryEditDialog extends StatefulWidget {
  final PhoneDirectoryEntry entry;
  final PhoneDirectoryController controller;

  const _PhoneDirectoryEditDialog({
    required this.entry,
    required this.controller,
  });

  @override
  State<_PhoneDirectoryEditDialog> createState() =>
      _PhoneDirectoryEditDialogState();
}

class _PhoneDirectoryEditDialogState extends State<_PhoneDirectoryEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _businessController;
  late final TextEditingController _lastNamePController;
  late final TextEditingController _lastNameMController;
  late final TextEditingController _clientNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _streetController;
  late final TextEditingController _numberController;
  late final TextEditingController _coloniaController;
  late final TextEditingController _postalCodeController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _businessController = TextEditingController(text: entry.businessName);
    _lastNamePController = TextEditingController(text: entry.lastNameP);
    _lastNameMController = TextEditingController(text: entry.lastNameM);
    _clientNameController = TextEditingController(text: entry.clientName);
    _phoneController = TextEditingController(text: entry.phone);
    _streetController = TextEditingController(text: entry.street);
    _numberController = TextEditingController(text: entry.number);
    _coloniaController = TextEditingController(text: entry.colonia);
    _postalCodeController = TextEditingController(text: entry.postalCode);
  }

  @override
  void dispose() {
    _businessController.dispose();
    _lastNamePController.dispose();
    _lastNameMController.dispose();
    _clientNameController.dispose();
    _phoneController.dispose();
    _streetController.dispose();
    _numberController.dispose();
    _coloniaController.dispose();
    _postalCodeController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;

    setState(() {
      _saving = true;
    });

    try {
      final result = await widget.controller.saveClient(
        PhoneDirectoryEditInput(
          externalId: widget.entry.externalId,
          externalBranchId: widget.entry.externalBranchId,
          businessName: _businessController.text.trim(),
          clientName: _clientNameController.text.trim(),
          lastNameP: _lastNamePController.text.trim(),
          lastNameM: _lastNameMController.text.trim(),
          phone: _phoneController.text.trim(),
          street: _streetController.text.trim(),
          number: _numberController.text.trim(),
          colonia: _coloniaController.text.trim(),
          postalCode: _postalCodeController.text.trim(),
        ),
      );

      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error al guardar: $error')));
    }
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obligatorio';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;

    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Editar cliente',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cancelar',
                          onPressed: _saving
                              ? null
                              : () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Datos base - solo lectura',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ReadOnlyPill(
                          label: 'ID FROG',
                          value: entry.externalId,
                        ),
                        _ReadOnlyPill(
                          label: 'Sucursal',
                          value: entry.externalBranchId,
                        ),
                        _ReadOnlyPill(
                          label: 'Ruta',
                          value: entry.route.toString(),
                        ),
                        _ReadOnlyPill(
                          label: 'Frecuencia',
                          value: entry.frequency.toString(),
                        ),
                        _ReadOnlyPill(
                          label: 'Orden',
                          value: entry.routeOrder.toString(),
                        ),
                      ],
                    ),
                    if (entry.hasPhoneConflict) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: Text(
                          'Conflicto de teléfono: TA tiene "${entry.clientPhone}" y el directorio tiene "${entry.phone}". No se sobrescribe automáticamente.',
                          style: TextStyle(color: Colors.amber.shade900),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text(
                      'Datos editables',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _businessController,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del negocio',
                      ),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _lastNamePController,
                      decoration: const InputDecoration(
                        labelText: 'Apellido paterno',
                      ),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _lastNameMController,
                      decoration: const InputDecoration(
                        labelText: 'Apellido materno',
                      ),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _clientNameController,
                      decoration: const InputDecoration(labelText: 'Nombres'),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _phoneController,
                      decoration: const InputDecoration(labelText: 'Teléfono'),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _streetController,
                      decoration: const InputDecoration(labelText: 'Calle'),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _numberController,
                      decoration: const InputDecoration(labelText: 'Número'),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _coloniaController,
                      decoration: const InputDecoration(labelText: 'Colonia'),
                      validator: _required,
                    ),
                    TextFormField(
                      controller: _postalCodeController,
                      decoration: const InputDecoration(
                        labelText: 'Código postal',
                      ),
                      keyboardType: TextInputType.number,
                      validator: _required,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => Navigator.pop(context),
                          child: const Text('Cancelar'),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: const Text('Guardar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyPill extends StatelessWidget {
  final String label;
  final String value;

  const _ReadOnlyPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline, size: 14, color: Colors.black54),
          const SizedBox(width: 6),
          Text(
            '$label: $value',
            style: const TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneDirectoryEntryCard extends StatelessWidget {
  final PhoneDirectoryEntry entry;
  final VoidCallback onDoubleTap;

  const _PhoneDirectoryEntryCard({
    required this.entry,
    required this.onDoubleTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: onDoubleTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MetaChip(label: 'Ruta ${entry.route}'),
                _MetaChip(label: 'Frecuencia ${entry.frequency}'),
                _MetaChip(label: 'Orden ${entry.routeOrder}'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              entry.businessName.isEmpty
                  ? 'Negocio sin nombre'
                  : entry.businessName,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            if (entry.clientFullName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(entry.clientFullName),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.phone_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.phone.isEmpty ? 'Sin teléfono' : entry.phone,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (entry.hasPhoneConflict) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.warning_amber_outlined,
                    size: 18,
                    color: Colors.amber.shade800,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(entry.addressLine),
            Text('Colonia: ${entry.colonia}'),
            Text('Código postal: ${entry.postalCode}'),
            const SizedBox(height: 10),
            Text(
              'ID FROG: ${entry.externalId}  /  Sucursal: ${entry.externalBranchId}',
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;

  const _MetaChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.blueGrey.shade50,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.blueGrey.shade900,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PhoneDirectoryActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool busy;
  final VoidCallback onTap;

  const _PhoneDirectoryActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: busy ? null : onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.blueGrey.shade50,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: Colors.blueGrey.shade900),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.black54, height: 1.4),
                  ),
                ],
              ),
            ),
            if (busy)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
          ],
        ),
      ),
    );
  }
}
