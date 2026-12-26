import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/data/auth_repository.dart';

class TeacherAssignmentsOverviewCubit
    extends AsyncDataCubit<TeacherAssignmentsResponseDto> {
  TeacherAssignmentsOverviewCubit(AuthRepository repo)
    : super(
        repo.fetchTeacherAssignments,
        fallbackErrorMessage: 'Unable to load assigned classes.',
      );
}

class TeacherSectionRosterCubit
    extends AsyncDataCubit<List<Map<String, dynamic>>> {
  TeacherSectionRosterCubit(AuthRepository repo, String sectionId)
    : super(
        () => repo.fetchTeacherClassRoster(sectionId),
        fallbackErrorMessage: 'Unable to load class roster.',
      );
}

class TeacherManagedAssignmentsCubit
    extends AsyncDataCubit<List<Map<String, dynamic>>> {
  TeacherManagedAssignmentsCubit(AcademicModulesRepository repo)
    : super(
        repo.fetchTeacherAssignments,
        fallbackErrorMessage: 'Unable to load assignments.',
      );
}

class TeacherManagedExamsCubit
    extends AsyncDataCubit<List<Map<String, dynamic>>> {
  TeacherManagedExamsCubit(AcademicModulesRepository repo)
    : super(
        repo.fetchTeacherExams,
        fallbackErrorMessage: 'Unable to load exams.',
      );
}

class TeacherManagedMaterialsCubit
    extends AsyncDataCubit<List<StudyMaterialDto>> {
  TeacherManagedMaterialsCubit(AcademicModulesRepository repo)
    : super(
        repo.fetchTeacherMaterials,
        fallbackErrorMessage: 'Unable to load study materials.',
      );
}
