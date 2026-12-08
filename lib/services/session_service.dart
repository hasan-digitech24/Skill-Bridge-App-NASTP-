
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:my_app/models/student_session_model.dart';

class SessionService {

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<List<StudentSessionModel>> getStudentSessions() async {

    // Get logged-in student
    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    // Get student's bookings
    final result = await _db
        .collection('bookings')
        .where('studentId', isEqualTo: user.uid)
        .get();

    List<StudentSessionModel> sessions = [];

    for (var doc in result.docs) {

      final data = doc.data();

      String bookingStatus = data['status'] ?? 'pending';

      // Convert Firebase status to app status
      StudentSessionStatus? status;

      if (bookingStatus == 'pending') {
        status = StudentSessionStatus.pending;
      } else if (bookingStatus == 'accepted' ||
          bookingStatus == 'confirmed') {
        status = StudentSessionStatus.confirmed;
      } else if (bookingStatus == 'completed') {
        status = StudentSessionStatus.completed;
      }

      // Don't display declined or cancelled bookings
      if (status == null) {
        continue;
      }

      // Get session date
      final timestamp = data['sessionStart'];

      if (timestamp is! Timestamp) {
        continue;
      }

      // Create session object
      StudentSessionModel session = StudentSessionModel(

        id: doc.id,

        tutorName: data['tutorName'] ?? 'Tutor',

        subject: data['subject'] ?? 'General',

        // Placeholder until tutor image upload is implemented
        image: 'assets/png/app_icon.png',

        start: timestamp.toDate(),

        durationMinutes:
        (data['durationMinutes'] as num?)?.toInt() ?? 60,

        isOnline: data['isOnline'] ?? false,

        fee: (data['totalFee'] as num?)?.toDouble() ??
            (data['price'] as num?)?.toDouble() ??
            0,

        status: status,

      );

      sessions.add(session);
    }

    return sessions;
  }
}
