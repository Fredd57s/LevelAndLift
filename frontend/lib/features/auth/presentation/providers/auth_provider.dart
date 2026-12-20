import 'package:flutter/material.dart';

import '../../data/auth_repository.dart';
import '../../domain/user_entity.dart';
import '../../../../core/network/api_session.dart';

class AuthProvider extends ChangeNotifier {
  final AuthRepository _repository = AuthRepository();

  UserEntity? currentUser;
  bool isLoading = false;
  String? errorMessage;

  void clearExpiredSession() {
    ApiSession.clear();
    currentUser = null;
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await _repository.logout();
    } finally {
      currentUser = null;
      notifyListeners();
    }
  }

  Future<bool> login(
    String username,
    String password, {
    bool register = false,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      // Simulación temporal para probar la UI si el endpoint en Java aún no existe:
      // await Future.delayed(const Duration(seconds: 1));
      // currentUser = UserEntity(id: 'user-flutter-123', username: username);

      // Llamada real al backend (Descomenta esto cuando el endpoint Java esté listo)
      currentUser = await _repository.login(
        username,
        password,
        register: register,
      );

      return true; // Login exitoso
    } catch (e) {
      errorMessage = e.toString().replaceAll('Exception: ', '');
      return false; // Login fallido
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
