import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'erp_scanner.dart';
import 'erp_zip_importer.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:tracker_osm/services/client_service.dart';

class ErpSelectorScreen extends StatefulWidget {
  const ErpSelectorScreen({super.key});

  @override
  State<ErpSelectorScreen> createState() => _ErpSelectorScreenState();
}

class _ErpSelectorScreenState extends State<ErpSelectorScreen> {
  List<ErpFileInfo> files = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      loading = true;
    });

    final status = await Permission.manageExternalStorage.status;

    if (!status.isGranted) {
      await openManageStoragePermission();

      // Esperar a que el usuario vuelva
      await Future.delayed(const Duration(seconds: 2));

      final newStatus = await Permission.manageExternalStorage.status;

      if (!newStatus.isGranted) {
        setState(() {
          loading = false;
        });
        return;
      }
    }

    try {
      final result = await ErpScanner.scan();

      if (!mounted) return;

      setState(() {
        files = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("Error ERP"),
          content: Text(e.toString()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cerrar"),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _import(String path) async {
    try {
      final rows = await ErpZipImporter.importZip(path);

      final summary = await ClientService().importClients(rows);

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("Importación completada"),
          content: Text(
            "Nuevos: ${summary['inserted']}\n"
            "Actualizados: ${summary['updated']}\n"
            "Ignorados: ${summary['ignored']}",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context, true);
              },
              child: const Text("OK"),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("Error ERP"),
          content: Text(e.toString()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cerrar"),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _manualPick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip', 'db'],
    );

    if (result == null) return;

    final path = result.files.single.path;

    if (path == null) return;

    _import(path);
  }

  Widget _fileCard(ErpFileInfo f) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        title: Text("${f.day}  Ruta ${f.route}"),
        subtitle: Text(
          "CEDIS ${f.cedis}  •  Preventista ${f.seller}\n${f.fileName}",
        ),
        trailing: ElevatedButton(
          onPressed: () => _import(f.filePath),
          child: const Text("Importar"),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Importar base ERP"),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : files.isEmpty
          ? _noFiles()
          : _fileList(),
    );
  }

  Widget _fileList() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: files.length,
            itemBuilder: (context, i) => _fileCard(files[i]),
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton.icon(
            icon: const Icon(Icons.folder_open),
            label: const Text("Seleccionar archivo manualmente"),
            onPressed: _manualPick,
          ),
        ),
      ],
    );
  }

  Widget _noFiles() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.folder_off, size: 64, color: Colors.grey),

            const SizedBox(height: 20),

            const Text(
              "No se encontraron bases ERP en:",
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 8),

            const Text(
              "/froid/backup",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 30),

            ElevatedButton.icon(
              icon: const Icon(Icons.folder_open),
              label: const Text("Seleccionar archivo manualmente"),
              onPressed: _manualPick,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> openManageStoragePermission() async {
    try {
      final intent = AndroidIntent(
        action: 'android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION',
        data: 'package:com.example.tracker_osm',
        flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
      );

      await intent.launch();
    } catch (e) {
      try {
        final intent = AndroidIntent(
          action: 'android.settings.MANAGE_ALL_FILES_ACCESS_PERMISSION',
          flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
        );

        await intent.launch();
      } catch (e) {
        await openAppSettings();
      }
    }
  }
}
