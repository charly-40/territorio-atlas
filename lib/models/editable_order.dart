class EditableOrder {
  final List<EditableOrderLine> lines;
  final List<EditableOrderGroup> groups;

  const EditableOrder({required this.lines, required this.groups});

  int get totalPieces {
    return lines.fold<int>(0, (total, line) => total + line.quantityPieces);
  }

  Map<int, int> get piecesByProductId {
    return {for (final line in lines) line.productId: line.quantityPieces};
  }
}

class EditableOrderLine {
  final int productId;
  final String productName;
  final String brand;
  final String presentation;
  final String profileId;
  final int quantityPieces;
  final int unitSalePieces;
  final int incrementPieces;
  final String captureMode;
  final bool fractionalSale;
  final bool showFlavors;

  const EditableOrderLine({
    required this.productId,
    required this.productName,
    required this.brand,
    required this.presentation,
    required this.profileId,
    required this.quantityPieces,
    required this.unitSalePieces,
    required this.incrementPieces,
    required this.captureMode,
    required this.fractionalSale,
    required this.showFlavors,
  });
}

class EditableOrderGroup {
  final String profileId;
  final String captureMode;
  final bool allowAssortment;
  final bool showFlavors;
  final int totalPieces;
  final List<int> productIds;

  const EditableOrderGroup({
    required this.profileId,
    required this.captureMode,
    required this.allowAssortment,
    required this.showFlavors,
    required this.totalPieces,
    required this.productIds,
  });
}
