import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:suvamove/providers/auth_provider.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository mockRepo;
  late ProviderContainer container;

  setUp(() {
    mockRepo = _MockAuthRepository();
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockRepo),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  test('login updates state to data on success and error on failure', () async {
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    when(() => mockRepo.signIn(email: 'a@b.com', password: 'MoveSafe1'))
        .thenAnswer((_) async => const Success(user));

    final notifier = container.read(authViewModelProvider.notifier);
    final res = await notifier.login(email: 'a@b.com', password: 'MoveSafe1');
    expect(res, const Success<AuthUser>(user));
    expect(container.read(authViewModelProvider).hasError, isFalse);

    const failure = UnauthorizedFailure(message: 'Incorrect password.');
    when(() => mockRepo.signIn(email: 'a@b.com', password: 'wrong'))
        .thenAnswer((_) async => const Failure(failure));

    await notifier.login(email: 'a@b.com', password: 'wrong');
    final state = container.read(authViewModelProvider);
    expect(state.hasError, isTrue);
    expect(state.error, failure);
  });

  test('register, logout, and resetPassword delegate to AuthRepository', () async {
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    when(
      () => mockRepo.register(
        name: 'Alex',
        email: 'a@b.com',
        password: 'MoveSafe1',
        workType: 'desk',
        disclaimerAccepted: true,
      ),
    ).thenAnswer((_) async => const Success(user));
    when(() => mockRepo.signOut())
        .thenAnswer((_) async => const Success(null));
    when(() => mockRepo.sendPasswordReset('a@b.com'))
        .thenAnswer((_) async => const Success(null));

    final notifier = container.read(authViewModelProvider.notifier);

    expect(
      await notifier.register(
        name: 'Alex',
        email: 'a@b.com',
        password: 'MoveSafe1',
        workType: 'desk',
        disclaimerAccepted: true,
      ),
      const Success<AuthUser>(user),
    );
    expect(await notifier.logout(), const Success<void>(null));
    expect(await notifier.resetPassword('a@b.com'), const Success<void>(null));
  });
}
