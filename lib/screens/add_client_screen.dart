import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import '../controllers/add_client_controller.dart';
import '../controllers/add_client_coordinator.dart';

class AddClientScreen extends StatefulWidget {
  final LatLng position;

  const AddClientScreen({super.key, required this.position});

  @override
  State<AddClientScreen> createState() => _AddClientScreenState();
}

class _AddClientScreenState extends State<AddClientScreen> {
  late final AddClientController _controller;
  final AddClientCoordinator _coordinator = AddClientCoordinator();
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
  final _routeController = TextEditingController();
  final _externalIdController = TextEditingController();
  final _obsController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = AddClientController();
    _controller.addListener(_onControllerChanged);
    _controller.loadRoutes();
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
    _routeController.dispose();
    _externalIdController.dispose();
    _obsController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _save() async {
    if (_controller.saving) return;
    if (!_formKey.currentState!.validate()) return;

    final success = await _controller.saveClient(
      position: widget.position,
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
      routeText: _routeController.text.trim(),
      externalId: _externalIdController.text.trim(),
      observations: _obsController.text.trim(),
    );

    if (!mounted || !success) return;

    final share = await _coordinator.confirmShare(context);
    if (share) {
      await _shareClient();
    }

    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _shareClient() async {
    final message =
        '''
NUEVO CLIENTE - TERRITORIO ATLAS

NEGOCIO:
${_businessController.text}

CLIENTE:
${_clientController.text} ${_lastNamePController.text} ${_lastNameMController.text}

DIRECCIÓN
Calle: ${_streetController.text}
Número: ${_numberController.text}

Entre calles:
${_street1Controller.text}
${_street2Controller.text}

Colonia: ${_colonyController.text}
Código Postal: ${_postalController.text}

FRECUENCIA:
${_controller.frequency}

EQUIPAMIENTO
Enfriador: ${_controller.fridge ? 'SI' : 'NO'}
Exhibidor: ${_controller.display ? 'SI' : 'NO'}
Hielera: ${_controller.cooler ? 'SI' : 'NO'}
Mesas: ${_controller.tables ? 'SI' : 'NO'}

ID OFICIAL:
${_externalIdController.text}

OBSERVACIONES:
${_obsController.text}

COORDENADAS
Lat: ${widget.position.latitude}
Lng: ${widget.position.longitude}

MAPA
https://maps.google.com/?q=${widget.position.latitude},${widget.position.longitude}

Enviado desde Territorio Atlas
''';

    await Share.share(message);
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obligatorio';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Cliente')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _businessController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del negocio',
                ),
                validator: _required,
              ),
              TextFormField(
                controller: _clientController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del cliente',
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
                decoration: const InputDecoration(labelText: 'TelÃ©fono'),
                keyboardType: TextInputType.phone,
              ),
              TextFormField(
                controller: _colonyController,
                decoration: const InputDecoration(labelText: 'Colonia'),
                validator: _required,
              ),
              const Divider(),
              const Text('Ruta', style: TextStyle(fontWeight: FontWeight.bold)),
              SwitchListTile(
                title: const Text('Ruta manual'),
                value: _controller.manualRoute,
                onChanged: (value) => _controller.setManualRoute(value),
              ),
              if (_controller.manualRoute)
                TextFormField(
                  controller: _routeController,
                  decoration: const InputDecoration(
                    labelText: 'Número de ruta (8 dígitos)',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Ingresa la ruta';
                    }
                    if (value.trim().length != 8) {
                      return 'La ruta debe tener 8 dígitos';
                    }
                    return null;
                  },
                )
              else
                DropdownButtonFormField<int>(
                  initialValue: _controller.selectedRoute,
                  items: _controller.routes
                      .map(
                        (route) => DropdownMenuItem(
                          value: route['route'] as int,
                          child: Text(
                            '${route['route']}  (${route['total']} clientes)',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => _controller.setSelectedRoute(value),
                  validator: (value) =>
                      value == null ? 'Selecciona una ruta' : null,
                ),
              const SizedBox(height: 16),
              const Text(
                'Frecuencia de visita',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              DropdownButtonFormField<int>(
                initialValue: _controller.frequency,
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 - Diario')),
                  DropdownMenuItem(
                    value: 2,
                    child: Text('2 - Lunes / Miércoles / Viernes'),
                  ),
                  DropdownMenuItem(
                    value: 3,
                    child: Text('3 - Martes / Jueves / Sábado'),
                  ),
                  DropdownMenuItem(value: 4, child: Text('4 - Lunes / Jueves')),
                  DropdownMenuItem(
                    value: 5,
                    child: Text('5 - Martes / Viernes'),
                  ),
                  DropdownMenuItem(
                    value: 6,
                    child: Text('6 - Miércoles / Sábado'),
                  ),
                ],
                onChanged: (value) => _controller.setFrequency(value),
                validator: (value) =>
                    value == null ? 'Selecciona frecuencia' : null,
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
                decoration: const InputDecoration(
                  labelText: 'ID Oficial (opcional)',
                ),
              ),
              TextFormField(
                controller: _obsController,
                decoration: const InputDecoration(labelText: 'Observaciones'),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _controller.saving ? null : _save,
                child: _controller.saving
                    ? const CircularProgressIndicator()
                    : const Text('Guardar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
