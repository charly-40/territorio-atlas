import '../db/database_helper.dart';
import '../models/need_estimate_item.dart';
import 'commercial_catalog_service.dart';
import 'product_name_service.dart';

class NeedEstimationService {
  Future<List<NeedEstimateItem>> getEstimatedNeeds(String customerId) async {
    final db = await DatabaseHelper.instance.database;

    final visitRows = await db.rawQuery(
      '''
      SELECT DISTINCT sale_date

      FROM sales_history

      WHERE customer_id = ?

      ORDER BY sale_date
      ''',
      [customerId],
    );

    final allDates =
        visitRows.map((row) => row['sale_date'].toString()).toList()
          ..sort(_compareSaleDates);

    if (allDates.isEmpty) {
      return [];
    }

    final visitCount = allDates.length < 10 ? allDates.length : 10;
    final analysisDates = allDates.sublist(allDates.length - visitCount);
    final analysisDateSet = analysisDates.toSet();
    final recentDates = analysisDates
        .sublist(analysisDates.length < 3 ? 0 : analysisDates.length - 3)
        .toSet();
    final todayWeekday = DateTime.now().weekday;
    final sameWeekdayDates = analysisDates.where((rawDate) {
      final parsed = _parseSaleDate(rawDate);

      return parsed != null && parsed.weekday == todayWeekday;
    }).toSet();
    final placeholders = analysisDates.map((_) => '?').join(',');

    final productRows = await db.rawQuery(
      '''
      SELECT
        sale_date,

        COALESCE(product_id, 0)
          as product_id,

        brand,

        presentation,

        SUM(sold_boxes)
          as visit_boxes

      FROM sales_history

      WHERE customer_id = ?
      AND sold_boxes > 0
      AND sale_date IN (
        $placeholders
      )

      GROUP BY
        sale_date,
        COALESCE(product_id, 0),
        brand,
        presentation
      ''',
      [customerId, ...analysisDates],
    );

    final products = <String, _NeedProductAccumulator>{};

    for (final row in productRows) {
      final saleDate = row['sale_date'].toString();

      if (!analysisDateSet.contains(saleDate)) {
        continue;
      }

      final productId = ((row['product_id'] ?? 0) as num).toInt();
      final brand = row['brand']?.toString() ?? '';
      final presentation = row['presentation']?.toString() ?? '';
      final visitBoxes = ((row['visit_boxes'] ?? 0) as num).toDouble();

      if (visitBoxes <= 0) {
        continue;
      }

      final key = '$productId|$brand|$presentation';
      final accumulator = products.putIfAbsent(
        key,
        () => _NeedProductAccumulator(
          productId: productId,
          brand: brand,
          presentation: presentation,
        ),
      );

      accumulator
        ..appearedDates.add(saleDate)
        ..totalBought += visitBoxes;

      if (recentDates.contains(saleDate)) {
        accumulator.appearedInRecentVisits = true;
      }

      if (sameWeekdayDates.contains(saleDate)) {
        accumulator.sameWeekdayAppearances++;
      }
    }

    final estimates = <NeedEstimateItem>[];

    for (final product in products.values) {
      final appearanceCount = product.appearedDates.length;

      if (appearanceCount == 0) {
        continue;
      }

      final frequency = appearanceCount / visitCount;
      final averageBought = product.totalBought / appearanceCount;
      final weekdaySignal = sameWeekdayDates.isEmpty
          ? 0.0
          : product.sameWeekdayAppearances / sameWeekdayDates.length;
      final suggestedQuantity = CommercialCatalogService.instance
          .normalizeQuantity(
            brand: product.brand,
            presentation: product.presentation,
            quantity: averageBought,
          );

      if (suggestedQuantity <= 0) {
        continue;
      }

      estimates.add(
        NeedEstimateItem(
          productId: product.productId,
          productName: ProductNameService.format(
            brand: product.brand,
            presentation: product.presentation,
          ),
          brand: product.brand,
          presentation: product.presentation,
          suggestedQuantity: suggestedQuantity,
          confidence: _confidence(
            frequency: frequency,
            appearedInRecentVisits: product.appearedInRecentVisits,
            weekdaySignal: weekdaySignal,
          ),
          frequency: frequency,
          averageBought: averageBought,
        ),
      );
    }

    estimates.sort((a, b) {
      final confidenceCompare = _confidenceWeight(
        b.confidence,
      ).compareTo(_confidenceWeight(a.confidence));

      if (confidenceCompare != 0) {
        return confidenceCompare;
      }

      final frequencyCompare = b.frequency.compareTo(a.frequency);

      if (frequencyCompare != 0) {
        return frequencyCompare;
      }

      return b.averageBought.compareTo(a.averageBought);
    });

    return estimates;
  }

  String _confidence({
    required double frequency,
    required bool appearedInRecentVisits,
    required double weekdaySignal,
  }) {
    if (frequency >= 0.60 && appearedInRecentVisits) {
      return 'Alta';
    }

    if (frequency >= 0.30 || weekdaySignal >= 0.50) {
      return 'Media';
    }

    return 'Baja';
  }

  int _confidenceWeight(String confidence) {
    switch (confidence) {
      case 'Alta':
        return 3;

      case 'Media':
        return 2;

      case 'Baja':
        return 1;

      default:
        return 0;
    }
  }

  int _compareSaleDates(String a, String b) {
    final aDate = _parseSaleDate(a);
    final bDate = _parseSaleDate(b);

    if (aDate == null && bDate == null) {
      return a.compareTo(b);
    }

    if (aDate == null) {
      return -1;
    }

    if (bDate == null) {
      return 1;
    }

    return aDate.compareTo(bDate);
  }

  DateTime? _parseSaleDate(String raw) {
    final clean = raw.trim();

    if (clean.isEmpty) {
      return null;
    }

    final isoCandidate = clean.replaceFirst(' ', 'T');
    final parsedIso = DateTime.tryParse(isoCandidate);

    if (parsedIso != null) {
      return DateTime(parsedIso.year, parsedIso.month, parsedIso.day);
    }

    final datePart = clean.split(' ').first;
    final slashParts = datePart.split('/');

    if (slashParts.length == 3) {
      final day = int.tryParse(slashParts[0]);
      final month = int.tryParse(slashParts[1]);
      final year = int.tryParse(slashParts[2]);

      if (day != null && month != null && year != null) {
        return DateTime(year, month, day);
      }
    }

    return null;
  }
}

class _NeedProductAccumulator {
  final int productId;

  final String brand;

  final String presentation;

  final Set<String> appearedDates = {};

  double totalBought = 0;

  bool appearedInRecentVisits = false;

  int sameWeekdayAppearances = 0;

  _NeedProductAccumulator({
    required this.productId,
    required this.brand,
    required this.presentation,
  });
}
