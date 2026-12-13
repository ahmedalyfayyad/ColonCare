import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/foundation.dart';

import 'package:coloncare/features/auth/data/models/user_model.dart';
import 'package:coloncare/features/auth/domain/entities/user_en.dart';

Exception _firebaseConnectivityException() => Exception(
      'Cannot reach Google (sign-in / reCAPTCHA). Fix network on this device: '
      'use a Google Play emulator image, Cold Boot the AVD, set DNS to 8.8.8.8, '
      'turn off host VPN, or try a real phone on Wi‑Fi. '
      'Hosts include identitytoolkit.googleapis.com and reCAPTCHA endpoints.',
    );

bool _looksLikeGoogleConnectivityFailure(String raw) {
  return raw.contains('unable to resolve host') ||
      raw.contains('no address associated with hostname') ||
      raw.contains('failed to resolve hostname') ||
      raw.contains('network error') ||
      raw.contains('unreachable host') ||
      raw.contains('interrupted connection') ||
      raw.contains('connection timed out') ||
      raw.contains('failed to connect') ||
      raw.contains('recaptcha');
}

Exception _authException(firebase_auth.FirebaseAuthException e) {
  final raw = (e.message ?? '').toLowerCase();
  if (_looksLikeGoogleConnectivityFailure(raw)) {
    return _firebaseConnectivityException();
  }

  switch (e.code) {
    case 'email-already-in-use':
      return Exception(
        'This email is already registered. Try signing in instead.',
      );
    case 'invalid-email':
      return Exception('Please enter a valid email address.');
    case 'weak-password':
      return Exception('Password is too weak. Use at least 6 characters.');
    case 'wrong-password':
    case 'invalid-credential':
      return Exception('Incorrect email or password.');
    case 'user-not-found':
      return Exception('No account found for this email.');
    case 'user-disabled':
      return Exception('This account has been disabled.');
    case 'network-request-failed':
    case 'internal-error':
      if (_looksLikeGoogleConnectivityFailure(raw)) {
        return _firebaseConnectivityException();
      }
      return Exception(
        'Connection problem. Check internet, try disabling VPN, '
        'or use an emulator image with Google Play. Then try again.',
      );
    case 'too-many-requests':
      return Exception('Too many attempts. Wait a few minutes and try again.');
    case 'operation-not-allowed':
      return Exception(
        'Email/password sign-in is disabled in Firebase. Enable it in the console.',
      );
    default:
      return Exception(e.message ?? 'Authentication failed (${e.code}).');
  }
}

Exception _unknownAuthError(Object e) {
  final msg = e.toString().toLowerCase();
  if (_looksLikeGoogleConnectivityFailure(msg)) {
    return _firebaseConnectivityException();
  }
  if (msg.contains('network') || msg.contains('timeout')) {
    return _firebaseConnectivityException();
  }
  return Exception('Something went wrong. Please try again.');
}

abstract class AuthRemoteDataSource {
  Future<UserModel> registerWithEmailAndPassword({
    required String email,
    required String password,
    required String fullName,
  });

  Future<UserModel> loginWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<void> logout();

  Future<void> resetPassword(String email);

  Future<UserModel?> getCurrentUser();

  Stream<User?> authStateChanges();

  Future<void> updateUserEmail(String newEmail);
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final firebase_auth.FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthRemoteDataSourceImpl({
    firebase_auth.FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? firebase_auth.FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  /// Ensures `users/{uid}` exists (creates or returns existing). Refreshes ID
  /// token first so Firestore security rules see a signed-in user.
  Future<UserModel> _syncUserDocument({
    required firebase_auth.User firebaseUser,
    required String email,
    String? fullName,
  }) async {
    await firebaseUser.getIdToken(true);
    final ref = _firestore.collection('users').doc(firebaseUser.uid);
    final snap = await ref.get();
    if (snap.exists && snap.data() != null) {
      return UserModel.fromFirestore(snap.data()!);
    }

    final trimmedName = fullName?.trim();
    final display = (firebaseUser.displayName ?? '').trim();
    final derivedName = (trimmedName != null && trimmedName.isNotEmpty)
        ? trimmedName
        : (display.isNotEmpty
            ? display
            : (email.contains('@') ? email.split('@').first : 'User'));

    final model = UserModel(
      uid: firebaseUser.uid,
      email: (firebaseUser.email ?? email).trim(),
      fullName: derivedName,
      createdAt: Timestamp.now(),
      doctorPhoneNumber: null,
    );
    await ref.set(model.toFirestore(), SetOptions(merge: true));
    return model;
  }

  Future<void> _primeRecaptchaIfAndroid() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _auth.initializeRecaptchaConfig();
    } catch (_) {}
  }

  @override
  Future<void> updateUserEmail(String newEmail) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No authenticated user found');
    }

    try {
      // 1. Update email in Firebase Authentication
      // await user.updateEmail(newEmail);

      // 2. Reload to make sure the local auth object is up-to-date
      await user.reload();

      // 3. Update the corresponding document in Firestore
      await _firestore.collection('users').doc(user.uid).update({
        'email': newEmail.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on firebase_auth.FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'requires-recent-login':
          throw Exception(
            'This operation requires recent authentication. '
                'Please sign out and sign in again.',
          );
        case 'email-already-in-use':
          throw Exception('This email is already in use by another account.');
        case 'invalid-email':
          throw Exception('The email address is badly formatted.');
        case 'user-not-found':
          throw Exception('No user found with the given identifier.');
        default:
          throw Exception('Failed to update email: ${e.message ?? e.code}');
      }
    } catch (e) {
      throw Exception('Unexpected error while updating email: $e');
    }
  }

  @override
  Future<UserModel> registerWithEmailAndPassword({
    required String email,
    required String password,
    required String fullName,
  }) async {
    await _primeRecaptchaIfAndroid();

    late final firebase_auth.UserCredential credential;
    var created = false;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 450 * attempt));
        await _primeRecaptchaIfAndroid();
      }
      try {
        credential = await _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        created = true;
        break;
      } on firebase_auth.FirebaseAuthException catch (e) {
        final retry = attempt < 2 &&
            (e.code == 'network-request-failed' || e.code == 'internal-error');
        if (retry) continue;
        throw _authException(e);
      } catch (e) {
        final low = e.toString().toLowerCase();
        final retry = attempt < 2 &&
            (low.contains('network') ||
                low.contains('recaptcha') ||
                low.contains('unreachable') ||
                low.contains('timeout'));
        if (retry) continue;
        throw _unknownAuthError(e);
      }
    }
    if (!created) {
      throw Exception(
        'Sign-up could not complete. Check your internet and try again.',
      );
    }

    final firebaseUser = credential.user;
    if (firebaseUser == null) {
      throw Exception('Registration failed — no user was returned.');
    }

    try {
      return await _syncUserDocument(
        firebaseUser: firebaseUser,
        email: email.trim(),
        fullName: fullName,
      );
    } catch (_) {
      try {
        await firebaseUser.delete();
      } catch (_) {}
      throw Exception(
        'Could not save your profile. Check your connection and Firestore rules, then try again.',
      );
    }
  }

  @override
  Future<UserModel> loginWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    firebase_auth.UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on firebase_auth.FirebaseAuthException catch (e) {
      throw _authException(e);
    }

    final firebaseUser = credential.user;
    if (firebaseUser == null) {
      throw Exception('Sign in failed – no user returned');
    }

    try {
      return await _syncUserDocument(
        firebaseUser: firebaseUser,
        email: email.trim(),
        fullName: null,
      );
    } catch (_) {
      throw Exception(
        'Signed in but could not load your profile. Check connection and try again.',
      );
    }
  }

  @override
  Future<void> logout() => _auth.signOut();

  @override
  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  @override
  Future<UserModel?> getCurrentUser() async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;

    final doc = await _firestore.collection('users').doc(firebaseUser.uid).get();

    if (doc.exists && doc.data() != null) {
      return UserModel.fromFirestore(doc.data()!);
    }

    try {
      return await _syncUserDocument(
        firebaseUser: firebaseUser,
        email: firebaseUser.email ?? '',
        fullName: firebaseUser.displayName,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<User?> authStateChanges() {
    return _auth.authStateChanges().asyncMap((firebaseUser) async {
      if (firebaseUser == null) return null;

      final doc = await _firestore.collection('users').doc(firebaseUser.uid).get();

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        return User(
          uid: data['uid'] as String,
          email: data['email'] as String,
          fullName: data['fullName'] as String,
          doctorPhoneNumber: data['doctorPhoneNumber'] as String?,
        );
      }

      try {
        final model = await _syncUserDocument(
          firebaseUser: firebaseUser,
          email: firebaseUser.email ?? '',
          fullName: firebaseUser.displayName,
        );
        return model.toEntity();
      } catch (_) {
        return null;
      }
    });
  }
}