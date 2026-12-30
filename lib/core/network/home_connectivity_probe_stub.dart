/// Web fallback reachability probe (browser manages network connectivity).
Future<bool> probeInternetReachability({
  Duration timeout = const Duration(milliseconds: 1400),
}) async {
  return true;
}
