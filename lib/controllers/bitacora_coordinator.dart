import 'package:share_plus/share_plus.dart';

class BitacoraCoordinator {
  Future<void> shareReport(String path) async {
    await Share.shareXFiles([XFile(path)]);
  }

  Future<void> shareText(String text) async {
    await Share.share(text);
  }
}
