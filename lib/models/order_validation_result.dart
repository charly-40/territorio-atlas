class OrderValidationResult {
  final bool isValid;
  final List<OrderValidationIssue> errors;
  final List<OrderValidationIssue> warnings;
  final List<OrderValidationIssue> suggestions;

  const OrderValidationResult({
    required this.isValid,
    required this.errors,
    required this.warnings,
    required this.suggestions,
  });
}

class OrderValidationIssue {
  final int? productId;
  final String affectedTarget;
  final String description;
  final int currentQuantityPieces;
  final int requiredQuantityPieces;
  final String violatedRule;

  const OrderValidationIssue({
    required this.productId,
    required this.affectedTarget,
    required this.description,
    required this.currentQuantityPieces,
    required this.requiredQuantityPieces,
    required this.violatedRule,
  });
}
