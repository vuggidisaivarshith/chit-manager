import 'package:chit_manager/domain/financial_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FinancialEngine - Paise & Formatting', () {
    test('converts rupees to integer paise accurately without float drift', () {
      expect(FinancialEngine.rupeesToPaise(1250.50), 125050);
      expect(FinancialEngine.rupeesToPaise(10000), 1000000);
      expect(FinancialEngine.formatPaise(12500000), '₹1,25,000');
      expect(FinancialEngine.formatPaise(125050), '₹1,250.50');
    });
  });

  group('FinancialEngine - FIFO Payment Allocation', () {
    test('splits ₹20,000 across two ₹10,000 open instalments', () {
      final slots = [
        const InstalmentSlot(
          scheduleId: 's1',
          instalmentNumber: 1,
          expectedPaise: 1000000,
          alreadyPaidPaise: 0,
        ),
        const InstalmentSlot(
          scheduleId: 's2',
          instalmentNumber: 2,
          expectedPaise: 1000000,
          alreadyPaidPaise: 0,
        ),
        const InstalmentSlot(
          scheduleId: 's3',
          instalmentNumber: 3,
          expectedPaise: 1000000,
          alreadyPaidPaise: 0,
        ),
      ];

      final plan = FinancialEngine.allocatePaymentFifo(
        paymentPaise: 2000000,
        slots: slots,
      );

      expect(plan.allocations.length, 2);
      expect(plan.allocations[0].scheduleId, 's1');
      expect(plan.allocations[0].newStatus, 'paid');
      expect(plan.allocations[1].scheduleId, 's2');
      expect(plan.allocations[1].newStatus, 'paid');
      expect(plan.totalAllocatedPaise, 2000000);
      expect(plan.advanceRemainingPaise, 0);
    });

    test('handles partial payment and subsequent completion + advance', () {
      final slots = [
        const InstalmentSlot(
          scheduleId: 's1',
          instalmentNumber: 1,
          expectedPaise: 500000,
          alreadyPaidPaise: 200000,
        ),
      ];

      final plan = FinancialEngine.allocatePaymentFifo(
        paymentPaise: 400000, // ₹4,000 when only ₹3,000 is due
        slots: slots,
      );

      expect(plan.allocations.length, 1);
      expect(plan.allocations[0].allocatedPaise, 300000);
      expect(plan.allocations[0].newPaidPaise, 500000);
      expect(plan.allocations[0].newStatus, 'paid');
      expect(plan.advanceRemainingPaise, 100000); // ₹1,000 advance
    });
  });

  group('FinancialEngine - Configurable Auction Calculations', () {
    test('gross-basis 5% commission + floor-to-rupee dividend', () {
      // ₹5,00,000 chit, 20 members, ₹1,00,000 bid discount
      final res = FinancialEngine.calculateAuction(
        grossAmountPaise: 50000000,
        bidDiscountPaise: 10000000,
        totalSubscribers: 20,
        eligibleSubscribers: 18,
        config: const AuctionRuleConfig(
          commissionBasis: CommissionBasis.grossAmount,
          commissionBasisPoints: 500, // 5%
          dividendRounding: DividendRounding.floorToRupee,
          distributeToAllSubscribers: true,
        ),
      );

      expect(res.foremanCommissionPaise, 2500000); // ₹25,000
      expect(res.distributableDividendPoolPaise, 7500000); // ₹75,000
      expect(res.dividendPerMemberPaise, 375000); // ₹3,750
      expect(res.netWinnerPayoutPaise, 40000000); // ₹4,00,000
    });

    test('bid-discount commission + eligible-only distribution + deductions', () {
      final res = FinancialEngine.calculateAuction(
        grossAmountPaise: 10000000, // ₹1,00,000
        bidDiscountPaise: 2000000, // ₹20,000
        totalSubscribers: 10,
        eligibleSubscribers: 8,
        config: const AuctionRuleConfig(
          commissionBasis: CommissionBasis.bidDiscount,
          commissionBasisPoints: 500, // 5% of ₹20,000 = ₹1,000
          dividendRounding: DividendRounding.floorToRupee,
          distributeToAllSubscribers: false,
          otherDeductionsPaise: 20000, // ₹200
        ),
      );

      expect(res.foremanCommissionPaise, 100000); // ₹1,000
      expect(res.distributableDividendPoolPaise, 1880000); // ₹18,800
      expect(res.dividendPerMemberPaise, 235000); // ₹18,800 / 8 = ₹2,350
      expect(res.netWinnerPayoutPaise, 7980000); // ₹1,00,000 - ₹20,000 - ₹200
    });
  });
}
