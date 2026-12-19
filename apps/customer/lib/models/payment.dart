class Payment {
  const Payment({
    required this.planTitle,
    required this.amountTenge,
    required this.paidAt,
  });

  final String planTitle;
  final int amountTenge;
  final DateTime paidAt;
}
