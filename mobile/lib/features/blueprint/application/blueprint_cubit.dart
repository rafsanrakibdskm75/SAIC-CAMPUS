import '../../../core/bloc/async_data_cubit.dart';

/// Cubit powering Blueprint Teacher/Admin/SuperAdmin screens with proper
/// async [refresh] completion (fixes immediate-complete RefreshIndicator bug).
class BlueprintDataCubit extends AsyncDataCubit<Map<String, dynamic>> {
  BlueprintDataCubit(super.loader)
    : super(fallbackErrorMessage: 'Unable to load section data.');
}
