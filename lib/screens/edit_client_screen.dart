import 'package:flutter/material.dart';
import '../controllers/edit_client_controller.dart';
import '../controllers/edit_client_coordinator.dart';
import '../services/client_share_service.dart';
import '../services/client_coordinate_update_service.dart';

class EditClientScreen extends StatefulWidget {
  final int clientId;

  const EditClientScreen({super.key, required this.clientId});

  @override
  State<EditClientScreen> createState() => _EditClientScreenState();
}

class _EditClientScreenState extends State<EditClientScreen> {
  late final EditClientController _controller;
  final EditClientCoordinator _coordinator = EditClientCoordinator();
  final _formKey = GlobalKey<FormState>();

  final _businessController = TextEditingController();
  final _clientController = TextEditingController();
  final _lastNamePController = TextEditingController();
  final _lastNameMController = TextEditingController();
  final _streetController = TextEditingController();
  final _street1Controller = TextEditingController();
  final _street2Controller = TextEditingController();
  final _postalController = TextEditingController();
  final _numberController = TextEditingController();
  final _phoneController = TextEditingController();
  final _colonyController = TextEditingController();
  final _externalIdController = TextEditingController();
  final _obsController = TextEditingController();
  double? _latitude;
  double? _longitude;
  bool _capturingCoordinates = false;
  bool _coordinatesPending = false;
  final ClientCoordinateUpdateService _coordinateService =
      ClientCoordinateUpdateService();

  @override
  void initState() {
    super.initState();
    _controller = EditClientController();
    _controller.addListener(_onControllerChanged);
    _loadClient();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _businessController.dispose();
    _clientController.dispose();
    _lastNamePController.dispose();
    _lastNameMController.dispose();
    _streetController.dispose();
    _street1Controller.dispose();
    _street2Controller.dispose();
    _postalController.dispose();
    _numberController.dispose();
    _phoneController.dispose();
    _colonyController.dispose();
    _externalIdController.dispose();
    _obsController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadClient() async {
    final data = await _controller.loadClient(widget.clientId);
    if (!mounted) return;
    if (data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se encontró el cliente')),
      );
      Navigator.pop(context);
      return;
    }

    _businessController.text = data['business_name'] ?? '';
    _clientController.text = data['client_name'] ?? '';
    _lastNamePController.text = data['last_name_p'] ?? '';
    _lastNameMController.text = data['last_name_m'] ?? '';
    _streetController.text = data['street'] ?? '';
    _street1Controller.text = data['street1'] ?? '';
    _street2Controller.text = data['street2'] ?? '';
    _postalController.text = data['postal_code'] ?? '';
    _numberController.text = data['number'] ?? '';
    _phoneController.text = data['phone'] ?? '';
    _colonyController.text = data['colonia'] ?? '';
    _externalIdController.text = data['external_id'] ?? '';
    _obsController.text = data['ta_observation'] ?? '';
    _latitude = _asDouble(data['lat']);
    _longitude = _asDouble(data['lng']);
    _coordinatesPending = await _coordinateService.hasPendingCoordinates(
      widget.clientId,
    );

    setState(() {});
  }

  Future<void> _captureCoordinates() async {
    setState(() => _capturingCoordinates = true);
    try {
      final position = await _coordinateService.captureCurrentPosition();
      await _coordinateService.savePendingCoordinates(
        clientId: widget.clientId,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _coordinatesPending = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Coordenadas guardadas localmente; pendientes de confirmación de FROG.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se actualizaron las coordenadas: $error')),
      );
    } finally {
      if (mounted) setState(() => _capturingCoordinates = false);
    }
  }

  double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final success = await _controller.saveClient(
      clientId: widget.clientId,
      businessName: _businessController.text.trim(),
      clientName: _clientController.text.trim(),
      lastNameP: _lastNamePController.text.trim(),
      lastNameM: _lastNameMController.text.trim(),
      street: _streetController.text.trim(),
      street1: _street1Controller.text.trim(),
      street2: _street2Controller.text.trim(),
      postalCode: _postalController.text.trim(),
      number: _numberController.text.trim(),
      phone: _phoneController.text.trim(),
      colony: _colonyController.text.trim(),
      externalId: _externalIdController.text.trim(),
      observations: _obsController.text.trim(),
    );

    if (!mounted) return;

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error al guardar el cliente')),
      );
      return;
    }

    Navigator.pop(context, true);
  }

  Future<void> _deleteClient() async {
    final confirm = await _coordinator.confirmDelete(context);
    if (!confirm) return;

    final success = await _controller.deleteClient(widget.clientId);
    if (!mounted) return;
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar el cliente')),
      );
      return;
    }

    Navigator.pop(context, true);
  }

  Future<void> _shareClient() async {
    final latitude = _latitude;
    final longitude = _longitude;

    if (latitude == null || longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay coordenadas para compartir')),
      );
      return;
    }

    await ClientShareService().shareClient(
      businessName: _businessController.text,
      clientName: _clientController.text,
      lastNameP: _lastNamePController.text,
      lastNameM: _lastNameMController.text,
      street: _streetController.text,
      street1: _street1Controller.text,
      street2: _street2Controller.text,
      colony: _colonyController.text,
      postalCode: _postalController.text,
      number: _numberController.text,
      frequency: _controller.frequency,
      fridge: _controller.fridge,
      display: _controller.display,
      cooler: _controller.cooler,
      tables: _controller.tables,
      externalId: _externalIdController.text,
      observations: _obsController.text,
      latitude: latitude,
      longitude: longitude,
    );
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obligatorio';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_controller.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar Cliente'),
        actions: [
          IconButton(
            tooltip: 'Compartir cliente',
            icon: const Icon(Icons.share),
            onPressed: _shareClient,
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _deleteClient,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _businessController,
                decoration: const InputDecoration(labelText: 'Negocio'),
                validator: _required,
              ),
              TextFormField(
                controller: _clientController,
                decoration: const InputDecoration(labelText: 'Cliente'),
                validator: _required,
              ),
              TextFormField(
                controller: _lastNamePController,
                decoration: const InputDecoration(
                  labelText: 'Apellido Paterno',
                ),
                validator: _required,
              ),
              TextFormField(
                controller: _lastNameMController,
                decoration: const InputDecoration(
                  labelText: 'Apellido Materno',
                ),
                validator: _required,
              ),
              const Divider(),
              TextFormField(
                controller: _streetController,
                decoration: const InputDecoration(labelText: 'Calle'),
                validator: _required,
              ),
              TextFormField(
                controller: _street1Controller,
                decoration: const InputDecoration(labelText: 'Entre calle 1'),
                validator: _required,
              ),
              TextFormField(
                controller: _street2Controller,
                decoration: const InputDecoration(labelText: 'Entre calle 2'),
                validator: _required,
              ),
              TextFormField(
                controller: _postalController,
                decoration: const InputDecoration(labelText: 'Código Postal'),
                keyboardType: TextInputType.number,
                validator: _required,
              ),
              TextFormField(
                controller: _numberController,
                decoration: const InputDecoration(labelText: 'Número'),
                validator: _required,
              ),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(labelText: 'Teléfono'),
                keyboardType: TextInputType.phone,
              ),
              TextFormField(
                controller: _colonyController,
                decoration: const InputDecoration(labelText: 'Colonia'),
                validator: _required,
              ),
              const Divider(),
              const Text('Frecuencia'),
              DropdownButtonFormField<int>(
                initialValue: _controller.frequency,
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Diario')),
                  DropdownMenuItem(value: 2, child: Text('L-M-V')),
                  DropdownMenuItem(value: 3, child: Text('M-J-S')),
                  DropdownMenuItem(value: 4, child: Text('L-J')),
                  DropdownMenuItem(value: 5, child: Text('M-V')),
                  DropdownMenuItem(value: 6, child: Text('M-S')),
                ],
                onChanged: (value) => _controller.setFrequency(value),
                validator: (value) =>
                    value == null ? 'Selecciona frecuencia' : null,
              ),
              const Divider(),
              TextFormField(
                initialValue: _controller.routeOrder.toString(),
                decoration: const InputDecoration(
                  labelText: 'Orden de recorrido',
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => _controller.setRouteOrder(
                  int.tryParse(value) ?? _controller.routeOrder,
                ),
              ),
              const Divider(),
              CheckboxListTile(
                title: const Text('Enfriador'),
                value: _controller.fridge,
                onChanged: (value) => _controller.setFridge(value ?? false),
              ),
              CheckboxListTile(
                title: const Text('Exhibidor'),
                value: _controller.display,
                onChanged: (value) => _controller.setDisplay(value ?? false),
              ),
              CheckboxListTile(
                title: const Text('Hielera'),
                value: _controller.cooler,
                onChanged: (value) => _controller.setCooler(value ?? false),
              ),
              CheckboxListTile(
                title: const Text('Mesas'),
                value: _controller.tables,
                onChanged: (value) => _controller.setTables(value ?? false),
              ),
              const Divider(),
              TextFormField(
                controller: _externalIdController,
                decoration: const InputDecoration(labelText: 'ID Oficial'),
              ),
              TextFormField(
                controller: _obsController,
                decoration: const InputDecoration(
                  labelText: 'Observaciones TA',
                ),
              ),
              const Divider(),
              OutlinedButton.icon(
                onPressed: _capturingCoordinates ? null : _captureCoordinates,
                icon: _capturingCoordinates
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
                label: Text(
                  _capturingCoordinates
                      ? 'Obteniendo ubicación…'
                      : 'Actualizar coordenadas desde GPS',
                ),
              ),
              if (_latitude != null && _longitude != null)
                Text(
                  'GPS: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                ),
              if (_coordinatesPending)
                const Text(
                  'Pendiente de confirmación del sistema central',
                  style: TextStyle(color: Colors.deepOrange),
                ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _save,
                child: const Text('Guardar Cambios'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
