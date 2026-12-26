import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_gate_cubit.dart';
import '../../app/theme/theme_cubit.dart';
import '../../features/academic_modules/data/academic_modules_repository.dart';
import '../../features/academic_modules/presentation/document_file_picker.dart';
import '../../features/authentication/application/auth_bloc.dart';
import '../../features/authentication/data/auth_repository.dart';
import '../../features/authentication/presentation/college_id_picker.dart';
import '../../features/blueprint/data/blueprint_api.dart';
import '../../features/campus_services/data/campus_services_repository.dart';
import '../../features/messages/data/messages_repository.dart';
import '../../features/notifications/application/notifications_bloc.dart';
import '../../features/notifications/application/push_notification_service.dart';
import '../../features/notifications/data/notifications_repository.dart';
import '../../features/profile/presentation/student_avatar_picker.dart';
import '../config/app_config.dart';
import '../database/app_database.dart';
import '../localization/locale_cubit.dart';
import '../network/dns_failover_manager.dart';
import '../network/download_launcher.dart';
import '../network/network_client.dart';
import '../network/network_config.dart';
import '../security/app_security_service.dart';
import '../security/biometric_auth_service.dart';
import '../storage/secure_token_storage.dart';

/// Root dependency injection and global BLoC scope for SAIC CAMPUS.
///
/// Uses [MultiRepositoryProvider] and [MultiBlocProvider] with optional test
/// overrides so production runs cleanly with automatic disposal while widget
/// tests can inject fakes in full isolation.
class SaicAppScope extends StatefulWidget {
  const SaicAppScope({
    super.key,
    required this.child,
    this.networkConfig,
    this.dnsFailoverManager,
    this.networkClient,
    this.dio,
    this.tokenStorage,
    this.database,
    this.downloadLauncher,
    this.appSecurityService,
    this.biometricAuthService,
    this.authRepository,
    this.studentLookup,
    this.academicModulesRepository,
    this.campusServicesRepository,
    this.messagesRepository,
    this.notificationsRepository,
    this.pushNotificationService,
    this.blueprintApi,
    this.collegeIdPicker,
    this.academicDocumentPicker,
    this.studentAvatarPicker,
    this.authBloc,
    this.themeCubit,
    this.localeCubit,
    this.appGateCubit,
    this.notificationsBloc,
    this.initialThemeMode = ThemeMode.system,
    this.initialLocale = const Locale('en'),
    this.hydratePreferences = true,
    this.autoCheckAppGate = true,
    this.autoRestoreAuth = true,
  });

  final Widget child;
  final NetworkConfig? networkConfig;
  final DnsFailoverManager? dnsFailoverManager;
  final NetworkClient? networkClient;
  final Dio? dio;
  final SecureTokenStorage? tokenStorage;
  final AppDatabase? database;
  final DownloadLauncher? downloadLauncher;
  final AppSecurityService? appSecurityService;
  final BiometricAuthService? biometricAuthService;
  final AuthRepository? authRepository;
  final StudentLookupFn? studentLookup;
  final AcademicModulesRepository? academicModulesRepository;
  final CampusServicesRepository? campusServicesRepository;
  final MessagesRepository? messagesRepository;
  final NotificationsRepository? notificationsRepository;
  final PushNotificationService? pushNotificationService;
  final BlueprintApi? blueprintApi;
  final CollegeIdPickerFn? collegeIdPicker;
  final AcademicDocumentPickerFn? academicDocumentPicker;
  final StudentAvatarPickerFn? studentAvatarPicker;
  final AuthBloc? authBloc;
  final ThemeCubit? themeCubit;
  final LocaleCubit? localeCubit;
  final AppGateCubit? appGateCubit;
  final NotificationsBloc? notificationsBloc;
  final ThemeMode initialThemeMode;
  final Locale initialLocale;
  final bool hydratePreferences;
  final bool autoCheckAppGate;
  final bool autoRestoreAuth;

  @override
  State<SaicAppScope> createState() => _SaicAppScopeState();
}

class _SaicAppScopeState extends State<SaicAppScope> {
  late final NetworkConfig _networkConfig;
  late final DnsFailoverManager _dnsFailoverManager;
  late final SecureTokenStorage _tokenStorage;
  late final NetworkClient _networkClient;
  late final Dio _dio;
  late final AppDatabase _database;
  late final DownloadLauncher _downloadLauncher;
  late final AppSecurityService _appSecurityService;
  late final BiometricAuthService _biometricAuthService;
  late final AuthRepository _authRepository;
  late final StudentLookupFn _studentLookup;
  late final AcademicModulesRepository _academicModulesRepository;
  late final CampusServicesRepository _campusServicesRepository;
  late final MessagesRepository _messagesRepository;
  late final NotificationsRepository _notificationsRepository;
  late final PushNotificationService _pushNotificationService;
  late final BlueprintApi _blueprintApi;
  late final CollegeIdPickerFn _collegeIdPicker;
  late final AcademicDocumentPickerFn _academicDocumentPicker;
  late final StudentAvatarPickerFn _studentAvatarPicker;

  late final AuthBloc _authBloc;
  late final ThemeCubit _themeCubit;
  late final LocaleCubit _localeCubit;
  late final AppGateCubit _appGateCubit;
  late final NotificationsBloc _notificationsBloc;

  bool _ownsFailover = false;
  bool _ownsNetworkClient = false;
  bool _ownsDatabase = false;
  bool _ownsPushService = false;
  bool _ownsAuthBloc = false;
  bool _ownsThemeCubit = false;
  bool _ownsLocaleCubit = false;
  bool _ownsAppGateCubit = false;
  bool _ownsNotificationsBloc = false;

  @override
  void initState() {
    super.initState();
    _networkConfig = widget.networkConfig ?? NetworkConfig.defaults();
    if (widget.dnsFailoverManager != null) {
      _dnsFailoverManager = widget.dnsFailoverManager!;
    } else {
      _dnsFailoverManager = createDefaultDnsFailoverManager(_networkConfig);
      _ownsFailover = true;
    }

    _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();

    if (widget.networkClient != null) {
      _networkClient = widget.networkClient!;
    } else {
      _networkClient = NetworkClient(
        config: _networkConfig,
        failoverManager: _dnsFailoverManager,
        tokenStorage: _tokenStorage,
      );
      _ownsNetworkClient = true;
    }
    _dio = widget.dio ?? _networkClient.dio;

    if (widget.database != null) {
      _database = widget.database!;
    } else {
      _database = AppDatabase();
      _ownsDatabase = true;
    }

    _downloadLauncher =
        widget.downloadLauncher ??
        DownloadLauncher(apiBaseUrl: AppConfig.apiBaseUrl);
    _appSecurityService = widget.appSecurityService ?? AppSecurityService();
    _biometricAuthService =
        widget.biometricAuthService ??
        BiometricAuthService(
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          ),
          LocalAuthentication(),
        );

    _authRepository =
        widget.authRepository ?? ApiAuthRepository(_dio, _tokenStorage);
    _studentLookup =
        widget.studentLookup ??
        (String studentIdNumber) async {
          final res = await _dio.get<Map<String, dynamic>>(
            '/auth/student-lookup',
            queryParameters: <String, dynamic>{
              'studentIdNumber': studentIdNumber.trim(),
            },
          );
          final data =
              res.data?['data'] as Map<String, dynamic>? ??
              const <String, dynamic>{};
          return StudentLookupResult.fromJson(data);
        };

    _academicModulesRepository =
        widget.academicModulesRepository ??
        ApiAcademicModulesRepository(_dio, _database);
    _campusServicesRepository =
        widget.campusServicesRepository ??
        ApiCampusServicesRepository(_dio, _database);
    _messagesRepository =
        widget.messagesRepository ?? MessagesRepository(_dio);
    _notificationsRepository =
        widget.notificationsRepository ??
        NotificationsRepository(_dio, _database);

    if (widget.pushNotificationService != null) {
      _pushNotificationService = widget.pushNotificationService!;
    } else {
      _pushNotificationService = PushNotificationService(
        _notificationsRepository,
      );
      _ownsPushService = true;
    }

    _blueprintApi = widget.blueprintApi ?? BlueprintApi(_dio);
    _collegeIdPicker = widget.collegeIdPicker ?? pickCollegeIdFromDevice;
    _academicDocumentPicker =
        widget.academicDocumentPicker ?? pickAcademicDocumentFromDevice;
    _studentAvatarPicker = widget.studentAvatarPicker ?? pickAvatarFromGallery;

    if (widget.authBloc != null) {
      _authBloc = widget.authBloc!;
    } else {
      _authBloc = AuthBloc(
        repository: _authRepository,
        tokenStorage: _tokenStorage,
        database: _database,
        pushService: _pushNotificationService,
        networkClient: _networkClient,
        autoRestore: widget.autoRestoreAuth,
      );
      _ownsAuthBloc = true;
    }

    if (widget.themeCubit != null) {
      _themeCubit = widget.themeCubit!;
    } else {
      _themeCubit = ThemeCubit(
        initialMode: widget.initialThemeMode,
        hydrate: widget.hydratePreferences,
      );
      _ownsThemeCubit = true;
    }

    if (widget.localeCubit != null) {
      _localeCubit = widget.localeCubit!;
    } else {
      _localeCubit = LocaleCubit(
        initialLocale: widget.initialLocale,
        hydrate: widget.hydratePreferences,
      );
      _ownsLocaleCubit = true;
    }

    if (widget.appGateCubit != null) {
      _appGateCubit = widget.appGateCubit!;
    } else {
      _appGateCubit = AppGateCubit(
        securityService: _appSecurityService,
        dio: _dio,
        autoCheck: widget.autoCheckAppGate,
      );
      _ownsAppGateCubit = true;
    }

    if (widget.notificationsBloc != null) {
      _notificationsBloc = widget.notificationsBloc!;
    } else {
      _notificationsBloc = NotificationsBloc(_notificationsRepository);
      _ownsNotificationsBloc = true;
    }
  }

  @override
  void dispose() {
    if (_ownsNotificationsBloc) _notificationsBloc.close();
    if (_ownsAppGateCubit) _appGateCubit.close();
    if (_ownsLocaleCubit) _localeCubit.close();
    if (_ownsThemeCubit) _themeCubit.close();
    if (_ownsAuthBloc) _authBloc.close();
    if (_ownsPushService) _pushNotificationService.dispose();
    if (_ownsDatabase) _database.close();
    if (_ownsNetworkClient) _networkClient.dispose();
    if (_ownsFailover) _dnsFailoverManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<NetworkConfig>.value(value: _networkConfig),
        RepositoryProvider<DnsFailoverManager>.value(value: _dnsFailoverManager),
        RepositoryProvider<NetworkClient>.value(value: _networkClient),
        RepositoryProvider<Dio>.value(value: _dio),
        RepositoryProvider<SecureTokenStorage>.value(value: _tokenStorage),
        RepositoryProvider<AppDatabase>.value(value: _database),
        RepositoryProvider<DownloadLauncher>.value(value: _downloadLauncher),
        RepositoryProvider<AppSecurityService>.value(value: _appSecurityService),
        RepositoryProvider<BiometricAuthService>.value(
          value: _biometricAuthService,
        ),
        RepositoryProvider<AuthRepository>.value(value: _authRepository),
        RepositoryProvider<StudentLookupFn>.value(value: _studentLookup),
        RepositoryProvider<AcademicModulesRepository>.value(
          value: _academicModulesRepository,
        ),
        RepositoryProvider<CampusServicesRepository>.value(
          value: _campusServicesRepository,
        ),
        RepositoryProvider<MessagesRepository>.value(value: _messagesRepository),
        RepositoryProvider<NotificationsRepository>.value(
          value: _notificationsRepository,
        ),
        RepositoryProvider<PushNotificationService>.value(
          value: _pushNotificationService,
        ),
        RepositoryProvider<BlueprintApi>.value(value: _blueprintApi),
        RepositoryProvider<CollegeIdPickerFn>.value(value: _collegeIdPicker),
        RepositoryProvider<AcademicDocumentPickerFn>.value(
          value: _academicDocumentPicker,
        ),
        RepositoryProvider<StudentAvatarPickerFn>.value(
          value: _studentAvatarPicker,
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: _authBloc),
          BlocProvider<ThemeCubit>.value(value: _themeCubit),
          BlocProvider<LocaleCubit>.value(value: _localeCubit),
          BlocProvider<AppGateCubit>.value(value: _appGateCubit),
          BlocProvider<NotificationsBloc>.value(value: _notificationsBloc),
        ],
        child: widget.child,
      ),
    );
  }
}
