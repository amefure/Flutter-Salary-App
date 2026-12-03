import 'dart:math';
import 'package:flutter/material.dart';
import 'package:salary/core/models/salary.dart';
import 'package:salary/core/models/dummy_source.dart';
import 'package:salary/feature/charts/domain/model/monthly_salary_summary_chart_item.dart';
import 'package:salary/feature/charts/domain/model/pie_chart_sector_data.dart';
import 'package:salary/feature/charts/domain/model/yearly_payment_chart_data.dart';
import 'package:salary/feature/charts/domain/model/yearly_salary_summary.dart'; // 型定義参照用

class SalaryAggregator {
  /// 棒グラフの表示年数：10年
  static const int DISPLAY_BAR_CHARTS = 5;
  static const int _summerSeasonStartMonth = 4;
  static const int _summerSeasonEndMonth = 9;

  /// 各グラフの計算元となる支払い元ベースの給料データを算出
  static Map<String, List<MonthlySalarySummaryItem>> groupBySourceAndMonth(
    List<Salary> salaries,
  ) {
    final Map<String, List<MonthlySalarySummaryItem>> result = {};

    for (final salary in salaries) {
      final sourceId = salary.source?.id ?? DummySource.unSetDummySource.id;
      result.putIfAbsent(sourceId, () => []);

      final createdAt = DateTime(
        salary.createdAt.year,
        salary.createdAt.month,
        1,
      );

      final index = result[sourceId]!.indexWhere(
        (s) =>
            s.createdAt.year == createdAt.year &&
            s.createdAt.month == createdAt.month,
      );

      if (index == -1) {
        result[sourceId]!.add(
          MonthlySalarySummaryItem(
            createdAt: createdAt,
            paymentAmount: salary.paymentAmount,
            netSalary: salary.netSalary,
            source: salary.source,
          ),
        );
      } else {
        final old = result[sourceId]![index];
        result[sourceId]![index] = MonthlySalarySummaryItem(
          createdAt: createdAt,
          paymentAmount: old.paymentAmount + salary.paymentAmount,
          netSalary: old.netSalary + salary.netSalary,
          source: old.source,
        );
      }
    }

    return result;
  }

  /// 折れ線グラフ用のデータを生成
  static List<List<MonthlySalarySummaryItem>> buildLineChartData({
    required Map<String, List<MonthlySalarySummaryItem>> groupedBySource,
    required List<PaymentSource> selectedSources,
    required int selectedYear,
  }) {
    final List<List<MonthlySalarySummaryItem>> result = [];

    /// 選択中の支払い元でフィルタリング
    final filteredMap =
        _includesAllSources(selectedSources)
            ? groupedBySource
            : Map.fromEntries(
              selectedSources.map(
                (source) => MapEntry(
                  source.id,
                  groupedBySource[source.id] ?? <MonthlySalarySummaryItem>[],
                ),
              ),
            );

    for (final salaries in filteredMap.values) {
      /// 選択年でフィルタリング & ソート
      final filtered =
          salaries.where((s) => s.createdAt.year == selectedYear).toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      if (filtered.isNotEmpty) {
        result.add(filtered);
      }
    }
    return result;
  }

  /// 円グラフ用のデータを生成
  static List<PieChartSectorData> buildPieChartData({
    required Map<String, List<MonthlySalarySummaryItem>> groupedBySource,
    required List<PaymentSource> selectedSources,
    required int selectedYear,
  }) {
    final List<PieChartSectorData> sectors = [];
    int totalAmount = 0;
    final selectedSourceIds =
        selectedSources.map((source) => source.id).toSet();

    // 1. 各支払い元の合計額を算出
    for (final entry in groupedBySource.entries) {
      if (!_includesAllSources(selectedSources) &&
          !selectedSourceIds.contains(entry.key)) {
        continue;
      }
      final entries = entry.value;
      final yearlyList = entries.where((s) => s.createdAt.year == selectedYear);
      if (yearlyList.isEmpty) continue;

      final sum = yearlyList.fold<int>(0, (prev, s) => prev + s.paymentAmount);
      if (sum <= 0) continue;

      totalAmount += sum;
      final source = yearlyList.first.source;

      sectors.add(
        PieChartSectorData(
          name: source?.name ?? DummySource.UNSET_TITLE,
          amount: sum,
          percentage: 0, // 後で計算
          color: source?.themaColorEnum.color ?? Colors.grey,
        ),
      );
    }

    if (totalAmount == 0) return [];

    // 2. 割合（%）を計算して返却
    return sectors
        .map(
          (s) => PieChartSectorData(
            name: s.name,
            amount: s.amount,
            percentage: (s.amount / totalAmount) * 100,
            color: s.color,
          ),
        )
        .toList();
  }

  /// グループ化されたデータから表示用の支払い元リストを抽出・ソート
  static List<PaymentSource> fetchExtractSortedSources(
    Map<String, List<MonthlySalarySummaryItem>> grouped,
  ) {
    final List<PaymentSource> sources = [
      ...grouped.values.map(
        (e) => e.firstOrNull?.source ?? DummySource.unSetDummySource,
      ),
    ]..sort((a, b) {
      // メイン設定を優先してソート
      final aValue = a.isMain ? 1 : 0;
      final bValue = b.isMain ? 1 : 0;
      return bValue - aValue;
    });

    /// ALLを追加
    return [DummySource.allDummySource, ...sources];
  }

  /// 「② 年収 & 賞与サマリーデータ」の計算
  static YearlySalarySummary calculateYearlySummary({
    required List<PaymentSource> selectedSources,
    required int selectedYear,
    required List<Salary> allSalaries,
  }) {
    final filtered =
        _includesAllSources(selectedSources)
            ? allSalaries
            : allSalaries.where((salary) {
              final sourceId =
                  salary.source?.id ?? DummySource.unSetDummySource.id;
              return selectedSources.any((source) => source.id == sourceId);
            }).toList();

    // 当年(総支給)
    int payment = 0;
    // 当年(手取り)
    int net = 0;
    // 前年(総支給)
    int prevPayment = 0;
    // 前年(手取り)
    int prevNet = 0;

    // 当年夏季賞与(総支給)
    int summerBonus = 0;
    // 当年冬季賞与(総支給)
    int winterBonus = 0;
    // 前年夏季賞与(総支給)
    int prevSummerBonus = 0;
    // 前年冬季賞与(総支給)
    int prevWinterBonus = 0;

    for (final s in filtered) {
      if (s.createdAt.year == selectedYear) {
        payment += s.paymentAmount;
        net += s.netSalary;

        if (s.isBonus &&
            s.createdAt.month >= _summerSeasonStartMonth &&
            s.createdAt.month <= _summerSeasonEndMonth) {
          summerBonus += s.paymentAmount;
        }
        if (s.isBonus && (s.createdAt.month >= 10 || s.createdAt.month <= 3)) {
          winterBonus += s.paymentAmount;
        }
      }

      if (s.createdAt.year == selectedYear - 1) {
        prevPayment += s.paymentAmount;
        prevNet += s.netSalary;

        if (s.isBonus &&
            s.createdAt.month >= _summerSeasonStartMonth &&
            s.createdAt.month <= _summerSeasonEndMonth) {
          prevSummerBonus += s.paymentAmount;
        }
        if (s.isBonus && (s.createdAt.month >= 10 || s.createdAt.month <= 3)) {
          prevWinterBonus += s.paymentAmount;
        }
      }
    }

    return YearlySalarySummary(
      paymentAmount: payment,
      netSalary: net,
      diffPaymentAmount: payment - prevPayment,
      diffNetSalary: net - prevNet,
      summerBonus: summerBonus,
      winterBonus: winterBonus,
      diffSummerBonus: summerBonus - prevSummerBonus,
      diffWinterBonus: winterBonus - prevWinterBonus,
    );
  }

  /// 「③ 年別合計金額(5年間)棒グラフ用データ」の計算
  static YearlyPaymentChartData buildYearlyPaymentBarChartData({
    required List<PaymentSource> selectedSources,
    required Map<String, List<MonthlySalarySummaryItem>> groupedBySource,
    required int endYear, // 基準となる終了年（例: 2026年なら 2022〜2026年を表示）
  }) {
    // 年ごとの総支給額を算出
    final Map<int, int> yearlySums = {};

    // 支払い元でフィルタリング
    final filtered =
        _includesAllSources(selectedSources)
            ? groupedBySource
            : Map.fromEntries(
              selectedSources.map(
                (source) => MapEntry(
                  source.id,
                  groupedBySource[source.id] ?? <MonthlySalarySummaryItem>[],
                ),
              ),
            );

    for (final list in filtered.values) {
      for (final s in list) {
        final year = s.createdAt.year;
        yearlySums[year] = (yearlySums[year] ?? 0) + s.paymentAmount;
      }
    }

    // endYear から過去5年分の年のリストを作成（昇順）
    final List<int> yearsToShow = [];
    for (int i = DISPLAY_BAR_CHARTS - 1; i >= 0; i--) {
      yearsToShow.add(endYear - i);
    }

    // 該当する年の金額を取得（データがない年は0）
    final amounts = yearsToShow.map((y) => yearlySums[y] ?? 0).toList();

    // ★この5年分のデータの中での最大値からmaxYを計算
    final maxY = calculateMaxY(amounts.map((e) => e.toDouble()));

    return YearlyPaymentChartData(
      years: yearsToShow,
      amounts: amounts,
      maxY: maxY.toDouble(),
    );
  }

  /// 数値配列の最大値を[paddingRate]係数で増長して丸めた値を取得
  static double calculateMaxY(
    Iterable<double> values, {
    double paddingRate = 0.1,
  }) {
    if (values.isEmpty) return 0;
    final maxValue = values.reduce(max);
    final padded = maxValue * (1 + paddingRate);
    // 例: 14532 → 15000
    final magnitude = pow(10, padded.toInt().toString().length - 1);
    return (padded / magnitude).ceil() * magnitude.toDouble();
  }

  static bool _includesAllSources(List<PaymentSource> selectedSources) {
    return selectedSources.isEmpty ||
        selectedSources.any(
          (source) => source.id == DummySource.allDummySource.id,
        );
  }
}
