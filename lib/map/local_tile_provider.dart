import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';

class LocalTileProvider extends TileProvider {
  final NetworkTileProvider _network = NetworkTileProvider(
    headers: {
      'Referer': 'https://www.openstreetmap.org/',
      'User-Agent': 'TerritorioAtlas/1.1.1 (contact: jcvv40@gmail.com)',
    },
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    // Devolvemos un ImageProvider que decidirá: archivo local o red
    return _LocalOrNetworkImage(coordinates, options, _network);
  }
}

class _LocalOrNetworkImage extends ImageProvider<_LocalOrNetworkImage> {
  final TileCoordinates coords;
  final TileLayer options;
  final NetworkTileProvider network;

  _LocalOrNetworkImage(this.coords, this.options, this.network);

  @override
  Future<_LocalOrNetworkImage> obtainKey(ImageConfiguration configuration) {
    return Future.value(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _LocalOrNetworkImage key,
    ImageDecoderCallback decode,
  ) {
    // Usamos OneFrameImageStreamCompleter para simplificar:
    return OneFrameImageStreamCompleter(_load());
  }

  Future<ImageInfo> _load() async {
    final dir = await getApplicationDocumentsDirectory();
    final path =
        "${dir.path}/offline_tiles/${coords.z}/${coords.x}/${coords.y}.png";

    final file = File(path);

    // 1) Si existe el tile offline → usarlo
    if (await file.exists()) {
      final provider = FileImage(file);
      final stream = provider.resolve(const ImageConfiguration());
      final completer = Completer<ImageInfo>();
      late ImageStreamListener listener;
      listener = ImageStreamListener((info, _) {
        completer.complete(info);
        stream.removeListener(listener);
      });
      stream.addListener(listener);
      return completer.future;
    }

    // 2) Si no existe → usar internet (provider por defecto de flutter_map)
    final provider = network.getImage(coords, options);
    final stream = provider.resolve(const ImageConfiguration());
    final completer = Completer<ImageInfo>();
    late ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      completer.complete(info);
      stream.removeListener(listener);
    });
    stream.addListener(listener);
    return completer.future;
  }
}
