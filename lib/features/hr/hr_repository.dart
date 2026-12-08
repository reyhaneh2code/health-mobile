import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/hr/hr_models.dart';

/// Read-only HR dashboard API (`view_hr_dashboard`).
///
/// Deliberately does not call `/api/hr/personnel*`: those expose individual
/// people and need extra permissions, which the app does not surface.
class HrRepository {
  HrRepository(this._client);

  final ApiClient _client;

  Future<HrStats> stats() => _client.getOne('/api/hr/stats', HrStats.fromJson);

  Future<List<TrendPoint>> headcountTrend({int months = 12}) =>
      _trend('/api/hr/analytics/headcount-trend', months);

  Future<List<TrendPoint>> vacancyTrend({int months = 12}) =>
      _trend('/api/hr/analytics/vacancy-trend', months);

  Future<List<TrendPoint>> _trend(String path, int months) async {
    final page = await _client.getPage(
      path,
      TrendPoint.fromJson,
      query: {'months': months},
    );
    return page.items;
  }

  Future<StaffingRatio> staffingRatio() => _client.getOne(
    '/api/hr/analytics/staffing-ratio',
    StaffingRatio.fromJson,
  );

  Future<VacancyList> vacancies() async {
    final page = await _client.getPage('/api/hr/vacancies', Vacancy.fromJson);
    return VacancyList(items: page.items, total: page.total);
  }

  Future<List<OrgNode>> orgRoots({int limit = 20}) async {
    final page = await _client.getPage(
      '/api/hr/org-chart/expandable',
      OrgNode.fromJson,
      query: {'initial_limit': limit},
    );
    return page.items;
  }

  Future<List<OrgNode>> subtree(int unitId) async {
    final page = await _client.getPage(
      '/api/hr/org-chart/subtree/$unitId',
      OrgNode.fromJson,
    );
    return page.items;
  }
}

final hrRepositoryProvider = Provider<HrRepository>(
  (ref) => HrRepository(ref.watch(apiClientProvider)),
);

final FutureProvider<HrStats> hrStatsProvider =
    FutureProvider.autoDispose<HrStats>(
      (ref) => ref.watch(hrRepositoryProvider).stats(),
    );

final FutureProvider<List<TrendPoint>> headcountTrendProvider =
    FutureProvider.autoDispose<List<TrendPoint>>(
      (ref) => ref.watch(hrRepositoryProvider).headcountTrend(),
    );

final FutureProvider<List<TrendPoint>> vacancyTrendProvider =
    FutureProvider.autoDispose<List<TrendPoint>>(
      (ref) => ref.watch(hrRepositoryProvider).vacancyTrend(),
    );

final FutureProvider<StaffingRatio> staffingRatioProvider =
    FutureProvider.autoDispose<StaffingRatio>(
      (ref) => ref.watch(hrRepositoryProvider).staffingRatio(),
    );

final FutureProvider<VacancyList> vacanciesProvider =
    FutureProvider.autoDispose<VacancyList>(
      (ref) => ref.watch(hrRepositoryProvider).vacancies(),
    );

final FutureProvider<List<OrgNode>> orgRootsProvider =
    FutureProvider.autoDispose<List<OrgNode>>(
      (ref) => ref.watch(hrRepositoryProvider).orgRoots(),
    );
