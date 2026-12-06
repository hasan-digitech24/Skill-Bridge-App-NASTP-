
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Register a new Student or Tutor
  Future<UserCredential> registerUser({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String role,
  }) async {
    final selectedRole = role.trim().toLowerCase();

    if (selectedRole != 'student' && selectedRole != 'tutor') {
      throw ArgumentError('Invalid user role.');
    }

    // Create account in Firebase Authentication
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw Exception('Unable to create user account.');
    }

    try {
      // Save user information in Firestore
      await _firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'fullName': fullName.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'role': selectedRole,
        'createdAt': FieldValue.serverTimestamp(),
      });

      return credential;
    } catch (error) {
      // Remove the Firebase account if saving the profile fails
      try {
        await user.delete();
      } catch (_) {
        // Preserve the original Firestore error
      }

      rethrow;
    }
  }


Future<String> loginUser({
  required String email,
  required String password,
}) async {

  // Login using Firebase Authentication
  UserCredential credential =
      await _auth.signInWithEmailAndPassword(
    email: email.trim(),
    password: password,
  );

  // Get the logged-in user
  User? user = credential.user;

  if (user == null) {
    throw Exception('User not found.');
  }

  // Get user information from Firestore
  DocumentSnapshot userData =
      await _firestore.collection('users').doc(user.uid).get();

  if (!userData.exists) {
    await _auth.signOut();
    throw Exception('User profile not found.');
  }

  // Get the user's role
  String role = userData.get('role');

  if (role != 'student' && role != 'tutor') {
    await _auth.signOut();
    throw Exception('Invalid user role.');
  }

  return role;
}

}
