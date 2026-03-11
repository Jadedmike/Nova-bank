class TransactionModel {
  final String type;
  final double amount;
  final DateTime date;

  TransactionModel({
    required this.type,
    required this.amount,
    required this.date,
  });
}