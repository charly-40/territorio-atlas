import 'package:flutter/material.dart';
import '../models/visit_context.dart';
import '../services/territory_intelligence_service.dart';
import '../widgets/commercial_insight_card.dart';

class InsightsPage extends StatefulWidget {
  final int customerId;

  final VisitContext context;

  const InsightsPage({
    super.key,
    required this.customerId,
    required this.context,
  });

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  final territoryIntelligenceService = TerritoryIntelligenceService();

  List<dynamic> insights = [];

  bool loading = true;

  @override
  void initState() {
    super.initState();

    loadInsights();
  }

  Future<void> loadInsights() async {
    final result = await territoryIntelligenceService.getInsights(
      context: widget.context,
    );

    if (!mounted) return;

    setState(() {
      insights = result;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recomendaciones comerciales')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : insights.isEmpty
          ? const Center(child: Text('No hay Recomendaciones disponibles'))
          : ListView.builder(
              itemCount: insights.length,
              itemBuilder: (context, index) {
                final item = insights[index];

                return CommercialInsightCard(insight: item);
              },
            ),
    );
  }
}
