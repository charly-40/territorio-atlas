import 'package:flutter/material.dart';

import '../models/commercial_insight.dart';

class CommercialInsightCard extends StatelessWidget {
  final CommercialInsight insight;

  const CommercialInsightCard({super.key, required this.insight});

  @override
  Widget build(BuildContext context) {
    final isUrgent = insight.priority >= 3;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: Icon(
          insight.type == 'reorder' ? Icons.history : Icons.trending_up,
        ),

        title: Text(
          insight.title,
          style: TextStyle(
            fontWeight: isUrgent ? FontWeight.bold : FontWeight.normal,
          ),
        ),

        subtitle: Text(insight.message),
      ),
    );
  }
}
