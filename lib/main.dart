import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'app/app.dart';
import 'app/config.dart';
import 'app/dependencies.dart';
import 'core/clock.dart';
import 'data/api_analytics_repository.dart';
import 'data/api_auth_repository.dart';
import 'data/api_client.dart';
import 'data/api_conversation_repository.dart';
import 'data/api_inbox_repository.dart';
import 'data/api_people_repository.dart';
import 'data/api_profile_repository.dart';
import 'data/api_push_repository.dart';
import 'data/api_ticket_repository.dart';
import 'data/api_zalo_repository.dart';
import 'data/device_image_library.dart';
import 'data/device_push.dart';
import 'data/memory_outbox.dart';
import 'data/memory_zalo_outbox.dart';
import 'data/secure_push_store.dart';
import 'data/secure_session_store.dart';
import 'repositories/zalo_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  if (config == null) {
    runApp(const ConfigErrorApp());
    return;
  }
  runApp(ChatBotMultiApp(dependencies: _createDependencies(config)));
}

/// Sống cùng tiến trình của app nên không cần hủy.
AppDependencies _createDependencies(AppConfig config) {
  const clock = SystemClock();
  final client = http.Client();
  final auth = ApiAuthRepository(
    config: config,
    client: client,
    store: const SecureSessionStore(),
    clock: clock,
  );
  final api = ApiClient(config: config, client: client, auth: auth);
  final conversations = ApiConversationRepository(api);
  final zalo = ApiZaloRepository(api);
  return AppDependencies(
    auth: auth,
    inbox: ApiInboxRepository(api),
    conversations: conversations,
    outbox: MemoryOutbox(
      conversations: conversations,
      auth: auth,
      clock: clock,
    ),
    images: const DeviceImageLibrary(),
    zalo: ZaloChannel(
      repository: zalo,
      outbox: MemoryZaloOutbox(repository: zalo, auth: auth, clock: clock),
    ),
    people: ApiPeopleRepository(api),
    profile: ApiProfileRepository(api, auth),
    tickets: ApiTicketRepository(api),
    pushDevice: DevicePush(),
    pushRepository: ApiPushRepository(api, auth),
    pushStore: const SecurePushStore(),
    analytics: ApiAnalyticsRepository(api),
  );
}
