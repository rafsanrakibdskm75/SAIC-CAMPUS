import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Global BLoC observer providing safe debug diagnostics without leaking
/// credentials, tokens, or PII into logs.
class SaicBlocObserver extends BlocObserver {
  const SaicBlocObserver();

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    if (kDebugMode) {
      debugPrint('[BLoC Error] ${bloc.runtimeType}: $error');
    }
  }
}
