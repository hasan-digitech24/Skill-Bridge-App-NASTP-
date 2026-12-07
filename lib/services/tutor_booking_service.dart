import 'package:my_app/models/session_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:my_app/models/booking_request_model.dart';

class TutorBookingService {

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<List<BookingRequestModel>> getTutorRequests() async {

    // Get logged-in tutor
    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    // Get tutor's booking requests
    final result = await _db
        .collection('bookings')
        .where('tutorId', isEqualTo: user.uid)
        .get();

    List<BookingRequestModel> requests = [];

    for (var doc in result.docs) {

      final data = doc.data();

      // Only show pending requests
      if (data['status'] != 'pending') {
        continue;
      }

      final sessionTime = data['sessionStart'];

      if (sessionTime is! Timestamp) {
        continue;
      }

      final createdTime = data['createdAt'];

      // Create booking request object
      BookingRequestModel request = BookingRequestModel(

        id: doc.id,

        studentName: data['studentName'] ?? 'Student',

        subject: data['subject'] ?? 'General',

        sessionStart: sessionTime.toDate(),

        createdAt: createdTime is Timestamp
            ? createdTime.toDate()
            : DateTime.now(),

        durationMinutes:
        (data['durationMinutes'] as num?)?.toInt() ?? 60,

        isOnline: data['isOnline'] == true,

        price: (data['price'] as num?)?.toDouble() ?? 0,

        status: RequestStatus.pending,

      );

      requests.add(request);
    }

    return requests;
  }



  Future<void> respondToRequest(
      String bookingId, {
        required bool accept,
      }) async {

    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    final userRef =
    _db.collection('users').doc(user.uid);

    final bookingRef =
    _db.collection('bookings').doc(bookingId);

    await _db.runTransaction((transaction) async {

      // Read user and booking
      final userDoc = await transaction.get(userRef);

      final bookingDoc = await transaction.get(bookingRef);

      if (userDoc.data()?['role'] != 'tutor') {
        throw Exception('Only tutors can respond.');
      }

      if (!bookingDoc.exists) {
        throw Exception('Booking not found.');
      }

      final data = bookingDoc.data()!;

      if (data['tutorId'] != user.uid) {
        throw Exception('This booking does not belong to you.');
      }

      if (data['status'] != 'pending') {
        throw Exception('This request has already been handled.');
      }

      // Get reservation IDs
      final reservationIds =
      List<String>.from(data['reservationIds'] ?? []);

      final slotCollection = _db
          .collection('tutors')
          .doc(user.uid)
          .collection('slotReservations');

      final slotRefs = reservationIds
          .map((id) => slotCollection.doc(id))
          .toList();

      // Read reservations before making changes
      List<DocumentSnapshot<Map<String, dynamic>>> slotDocs = [];

      if (!accept) {

        for (final ref in slotRefs) {
          slotDocs.add(await transaction.get(ref));
        }
      }

      // Update booking status
      transaction.update(bookingRef, {

        'status': accept ? 'accepted' : 'declined',

        'respondedAt': FieldValue.serverTimestamp(),

      });

      // Release time blocks if declined
      if (!accept) {

        for (int i = 0; i < slotRefs.length; i++) {

          if (slotDocs[i].exists) {
            transaction.delete(slotRefs[i]);
          }
        }
      }
    });
  }


  Future<List<SessionModel>> getTutorSessions() async {

    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    final result = await _db
        .collection('bookings')
        .where('tutorId', isEqualTo: user.uid)
        .get();

    List<SessionModel> sessions = [];

    for (var doc in result.docs) {

      final data = doc.data();

      final status = data['status'];

      if (status != 'accepted' && status != 'completed') {
        continue;
      }

      final timestamp = data['sessionStart'];

      if (timestamp is! Timestamp) {
        continue;
      }

      SessionModel session = SessionModel(

        id: doc.id,

        studentName: data['studentName'] ?? 'Student',

        subject: data['subject'] ?? 'General',

        start: timestamp.toDate(),

        durationMinutes:
        (data['durationMinutes'] as num?)?.toInt() ?? 60,

        isOnline: data['isOnline'] == true,

        price: (data['price'] as num?)?.toDouble() ?? 0,

        status: status == 'completed'
            ? SessionStatus.completed
            : SessionStatus.scheduled,

      );

      sessions.add(session);
    }

    return sessions;
  }

  Future<void> markSessionCompleted(String sessionId) async {

    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    final bookingRef =
    _db.collection('bookings').doc(sessionId);

    final bookingDoc = await bookingRef.get();

    if (!bookingDoc.exists) {
      throw Exception('Session not found.');
    }

    final data = bookingDoc.data()!;

    if (data['tutorId'] != user.uid) {
      throw Exception('This session does not belong to you.');
    }

    if (data['status'] != 'accepted') {
      throw Exception('Only accepted sessions can be completed.');
    }

    await bookingRef.update({

      'status': 'completed',

      'completedAt': FieldValue.serverTimestamp(),

    });
  }

}
