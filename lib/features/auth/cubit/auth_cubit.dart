import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repositories/auth_repository.dart';

// States
abstract class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class Authenticated extends AuthState {
  final User user;
  const Authenticated(this.user);
  @override
  List<Object?> get props => [user];
}

class Unauthenticated extends AuthState {}

class AuthFailure extends AuthState {
  final String message;
  const AuthFailure(this.message);
  @override
  List<Object?> get props => [message];
}

// Cubit
class AuthCubit extends Cubit<AuthState> {
  final AuthRepository _authRepository;

  AuthCubit(this._authRepository) : super(AuthInitial()) {
    _checkCurrentUser();
  }

  void _checkCurrentUser() {
    final user = _authRepository.currentUser;
    if (user != null) {
      emit(Authenticated(user));
    } else {
      emit(Unauthenticated());
    }
  }

  String _friendlyAuthError(AuthException e, {required bool isSignUp}) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'Email hoặc mật khẩu chưa đúng. Vui lòng kiểm tra và thử lại.';
    }
    if (msg.contains('user already registered')) {
      return 'Email này đã được đăng ký. Vui lòng chuyển sang Đăng nhập.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Tài khoản chưa xác nhận email. Vui lòng kiểm tra hộp thư của bạn.';
    }
    if (msg.contains('network') || msg.contains('socket')) {
      return 'Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và thử lại.';
    }
    return isSignUp
        ? 'Đăng ký chưa thành công. Vui lòng kiểm tra thông tin và thử lại.'
        : 'Đăng nhập chưa thành công. Vui lòng kiểm tra email, mật khẩu và thử lại.';
  }

  Future<void> signIn(String email, String password) async {
    emit(AuthLoading());
    try {
      final res = await _authRepository.signIn(
        email: email,
        password: password,
      );
      if (res.user != null) {
        emit(Authenticated(res.user!));
      } else {
        emit(Unauthenticated());
      }
    } on AuthException catch (e) {
      emit(AuthFailure(_friendlyAuthError(e, isSignUp: false)));
      emit(Unauthenticated());
    } catch (_) {
      emit(
        const AuthFailure(
          'Không thể đăng nhập lúc này. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
      emit(Unauthenticated());
    }
  }

  Future<void> signUp(String email, String password) async {
    emit(AuthLoading());
    try {
      final res = await _authRepository.signUp(
        email: email,
        password: password,
      );
      if (res.session != null && res.user != null) {
        emit(Authenticated(res.user!));
      } else {
        emit(
          const AuthFailure(
            'Đăng ký thành công! Hãy kiểm tra email xác nhận hoặc đăng nhập.',
          ),
        );
        emit(Unauthenticated());
      }
    } on AuthException catch (e) {
      emit(AuthFailure(_friendlyAuthError(e, isSignUp: true)));
      emit(Unauthenticated());
    } catch (_) {
      emit(
        const AuthFailure(
          'Không thể đăng ký lúc này. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
      emit(Unauthenticated());
    }
  }

  Future<void> signOut() async {
    await _authRepository.signOut();
    emit(Unauthenticated());
  }
}
