import 'package:intl/intl.dart';

enum CommissionBasis { grossAmount, bidDiscount }

enum DividendRounding { floorToRupee, exactPaise }

class InstalmentSlot {
  final String scheduleId;
  final int instalmentNumber;
  final int expectedPaise;
  final int alreadyPaidPaise;

  const InstalmentSlot({
    required this.scheduleId,
    required this.instalmentNumber,
    required this.expectedPaise,
    required this.alreadyPaidPaise,
  });

  int get remainingPaise =>
      (expectedPaise - alreadyPaidPaise).clamp(0, expectedPaise);
}

class InstalmentAllocation {
  final String scheduleId;
  final int instalmentNumber;
  final int allocatedPaise;
  final int newPaidPaise;
  final String newStatus; // 'paid', 'partial', 'unpaid'

  const InstalmentAllocation({
    required this.scheduleId,
    required this.instalmentNumber,
    required this.allocatedPaise,
    required this.newPaidPaise,
    required this.newStatus,
  });
}

class PaymentAllocationPlan {
  final List<InstalmentAllocation> allocations;
  final int totalAllocatedPaise;
  final int advanceRemainingPaise;

  const PaymentAllocationPlan({
    required this.allocations,
    required this.totalAllocatedPaise,
    required this.advanceRemainingPaise,
  });
}

class AuctionRuleConfig {
  final CommissionBasis commissionBasis;
  final int commissionBasisPoints; // 500 = 5.00%
  final DividendRounding dividendRounding;
  final bool distributeToAllSubscribers;
  final int otherDeductionsPaise;

  const AuctionRuleConfig({
    this.commissionBasis = CommissionBasis.grossAmount,
    this.commissionBasisPoints = 500,
    this.dividendRounding = DividendRounding.floorToRupee,
    this.distributeToAllSubscribers = true,
    this.otherDeductionsPaise = 0,
  });
}

class AuctionCalculationResult {
  final int grossAmountPaise;
  final int bidDiscountPaise;
  final int foremanCommissionPaise;
  final int otherDeductionsPaise;
  final int distributableDividendPoolPaise;
  final int dividendPerMemberPaise;
  final int remainderPaise;
  final int netWinnerPayoutPaise;

  const AuctionCalculationResult({
    required this.grossAmountPaise,
    required this.bidDiscountPaise,
    required this.foremanCommissionPaise,
    required this.otherDeductionsPaise,
    required this.distributableDividendPoolPaise,
    required this.dividendPerMemberPaise,
    required this.remainderPaise,
    required this.netWinnerPayoutPaise,
  });
}

class FinancialEngine {
  static final NumberFormat _inCurrencyWhole = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );
  static final NumberFormat _inCurrencyDecimals = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static int rupeesToPaise(double rupees) => (rupees * 100).round();

  static double paiseToRupees(int paise) => paise / 100.0;

  static String formatPaise(int paise, {bool showZeroPaise = false}) {
    if (!showZeroPaise && paise % 100 == 0) {
      return _inCurrencyWhole.format(paise ~/ 100);
    }
    return _inCurrencyDecimals.format(paise / 100.0);
  }

  /// Allocates [paymentPaise] across [slots] in chronological order (FIFO).
  /// Any excess beyond all open slots is tracked in [advanceRemainingPaise].
  static PaymentAllocationPlan allocatePaymentFifo({
    required int paymentPaise,
    required List<InstalmentSlot> slots,
  }) {
    if (paymentPaise <= 0) {
      throw ArgumentError.value(
          paymentPaise, 'paymentPaise', 'Payment must be positive');
    }

    final sorted = List<InstalmentSlot>.from(slots)
      ..sort((a, b) => a.instalmentNumber.compareTo(b.instalmentNumber));

    int remainingToAllocate = paymentPaise;
    int totalAllocated = 0;
    final List<InstalmentAllocation> allocations = [];

    for (final slot in sorted) {
      if (remainingToAllocate <= 0) break;
      final due = slot.remainingPaise;
      if (due <= 0) continue;

      final alloc = remainingToAllocate >= due ? due : remainingToAllocate;
      final newPaid = slot.alreadyPaidPaise + alloc;
      final status = newPaid >= slot.expectedPaise ? 'paid' : 'partial';

      allocations.add(InstalmentAllocation(
        scheduleId: slot.scheduleId,
        instalmentNumber: slot.instalmentNumber,
        allocatedPaise: alloc,
        newPaidPaise: newPaid,
        newStatus: status,
      ));

      remainingToAllocate -= alloc;
      totalAllocated += alloc;
    }

    return PaymentAllocationPlan(
      allocations: allocations,
      totalAllocatedPaise: totalAllocated,
      advanceRemainingPaise: remainingToAllocate,
    );
  }

  /// Configurable, agreement-specific auction calculation engine.
  static AuctionCalculationResult calculateAuction({
    required int grossAmountPaise,
    required int bidDiscountPaise,
    required int totalSubscribers,
    required int eligibleSubscribers,
    required AuctionRuleConfig config,
  }) {
    if (grossAmountPaise <= 0) {
      throw ArgumentError('Gross chit amount must be positive');
    }
    if (bidDiscountPaise < 0 || bidDiscountPaise > grossAmountPaise) {
      throw ArgumentError('Bid discount must be between 0 and gross amount');
    }
    if (totalSubscribers <= 0) {
      throw ArgumentError('Total subscribers must be positive');
    }

    final basisAmount = config.commissionBasis == CommissionBasis.grossAmount
        ? grossAmountPaise
        : bidDiscountPaise;

    // Basis points: 500 bps = 5.00%
    final commissionPaise = (basisAmount * config.commissionBasisPoints) ~/ 10000;

    final pool = (bidDiscountPaise - commissionPaise - config.otherDeductionsPaise)
        .clamp(0, grossAmountPaise);

    final divisor = config.distributeToAllSubscribers
        ? totalSubscribers
        : (eligibleSubscribers > 0 ? eligibleSubscribers : totalSubscribers);

    int dividendPerMember;
    if (config.dividendRounding == DividendRounding.floorToRupee) {
      final wholeRupees = (pool ~/ 100) ~/ divisor;
      dividendPerMember = wholeRupees * 100;
    } else {
      dividendPerMember = pool ~/ divisor;
    }

    final distributedTotal = dividendPerMember * divisor;
    final remainder = pool - distributedTotal;
    final netPayout =
        (grossAmountPaise - bidDiscountPaise - config.otherDeductionsPaise)
            .clamp(0, grossAmountPaise);

    return AuctionCalculationResult(
      grossAmountPaise: grossAmountPaise,
      bidDiscountPaise: bidDiscountPaise,
      foremanCommissionPaise: commissionPaise,
      otherDeductionsPaise: config.otherDeductionsPaise,
      distributableDividendPoolPaise: pool,
      dividendPerMemberPaise: dividendPerMember,
      remainderPaise: remainder,
      netWinnerPayoutPaise: netPayout,
    );
  }
}
