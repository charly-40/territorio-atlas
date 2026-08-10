import 'commercial_catalog_service.dart';

class CommercialRulesService {
  static List<String> get mixedBrands {
    return CommercialCatalogService.instance.mixedBrands;
  }

  static bool isMixedBrand(String brand) {
    return CommercialCatalogService.instance.isMixedBrand(brand);
  }

  static bool isLargePresentation(String presentation) {
    return CommercialCatalogService.instance.isLargePresentation(presentation);
  }

  static bool isSabrole(String brand) {
    final profile = CommercialCatalogService.instance.getProfileFor(
      brand: brand,
      presentation: '',
    );

    return profile.ventaFraccionada &&
        profile.effectiveIncrementoPiezas < profile.unidadVentaPiezas;
  }

  static double minimumCommercialUnit({
    required String brand,
    required String presentation,
  }) {
    final profile = CommercialCatalogService.instance.getProfileFor(
      brand: brand,
      presentation: presentation,
    );

    if (profile.unidadVentaPiezas <= 0) {
      return profile.capturaMinimaPiezas.toDouble();
    }

    return profile.capturaMinimaPiezas / profile.unidadVentaPiezas;
  }

  static double normalizeQuantity({
    required String brand,
    required String presentation,
    required double quantity,
  }) {
    return CommercialCatalogService.instance.normalizeQuantity(
      brand: brand,
      presentation: presentation,
      quantity: quantity,
    );
  }

  static String commercialFamily({
    required String brand,
    required String presentation,
  }) {
    return CommercialCatalogService.instance.commercialFamily(
      brand: brand,
      presentation: presentation,
    );
  }

  static String opportunityGroup({
    required String brand,
    required String presentation,
  }) {
    return CommercialCatalogService.instance.opportunityGroup(
      brand: brand,
      presentation: presentation,
    );
  }
}
