import 'dart:async';

import '../models/commercial_order.dart';

abstract class CommercialPipelineStep {
  FutureOr<CommercialOrder> execute(CommercialOrder order);
}
