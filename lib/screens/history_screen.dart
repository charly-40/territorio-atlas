import 'package:flutter/material.dart';
import '../controllers/history_controller.dart';
import 'replay_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final HistoryController _controller = HistoryController();

  @override
  void initState() {
    super.initState();
    _controller.onEvent = (message) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    };
    _controller.loadSessions();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openReplay(int sessionId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReplayScreen(sessionId: sessionId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Scaffold(
          appBar: AppBar(title: const Text('Sesiones')),
          body: ListView.builder(
            itemCount: _controller.sessions.length,
            itemBuilder: (context, index) {
              final s = _controller.sessions[index];

              final name =
                  (s['name'] != null && s['name'].toString().isNotEmpty)
                  ? s['name']
                  : 'Sesión ${s['id']}';

              return ListTile(
                title: Text(name),
                subtitle: Text(s['start_time'] ?? ''),
                leading: const Icon(Icons.route),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.download),
                      onPressed: () {
                        _controller.handleExportOptions(context, s['id']);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete),
                      color: Colors.red,
                      onPressed: () {
                        _controller.handleDeleteSession(context, s['id']);
                      },
                    ),
                  ],
                ),
                onTap: () {
                  _openReplay(s['id']);
                },
              );
            },
          ),
        );
      },
    );
  }
}
