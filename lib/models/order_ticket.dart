import 'order_capture.dart';
import '../services/order_persistence_gateway.dart';

class OrderTicketData {
  static const complaintPhoneDisplay = '779 688 2075';

  final PersistedOrderReference reference;
  final CalculatedOrder order;
  final String companyName;
  final String companyRfc;
  final String companyAddress;
  final String presaleDate;
  final String deliveryDate;
  final String routeCode;
  final String employeeName;
  final String clientCode;
  final String businessName;
  final String clientName;
  final String clientAddress;
  final String deliveryObservation;

  const OrderTicketData({
    required this.reference,
    required this.order,
    required this.companyName,
    required this.companyRfc,
    required this.companyAddress,
    required this.presaleDate,
    required this.deliveryDate,
    required this.routeCode,
    required this.employeeName,
    required this.clientCode,
    required this.businessName,
    required this.clientName,
    required this.clientAddress,
    required this.deliveryObservation,
  });
}
