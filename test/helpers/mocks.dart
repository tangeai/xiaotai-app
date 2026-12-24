import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/contacts/contact_repository.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockDeviceRepository extends Mock implements DeviceRepository {}

class MockGroupTalkRepository extends Mock implements GroupTalkRepository {}

class MockContactRepository extends Mock implements ContactRepository {}

class MockAgentRepository extends Mock implements AgentRepository {}

class MockAiResourceRepository extends Mock implements AiResourceRepository {}
