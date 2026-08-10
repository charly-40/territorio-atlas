import 'promotion.dart';

class VolumePromotion extends Promotion {
  final List<int> productIds;

  final double minBoxes;

  final double incrementalProfit;

  VolumePromotion({
    required super.id,
    required super.active,
    required super.model,
    required super.description,
    required this.productIds,
    required this.minBoxes,
    required this.incrementalProfit,
  });
}
