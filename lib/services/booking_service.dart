
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class BookingService {

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;


  Future<String> createBooking({

    required String tutorId,
    required String tutorName,
    required String subject,
    required DateTime sessionStart,
    required int durationMinutes,
    required bool isOnline,
    required double price,
    required double serviceFee,
    required double totalFee,

  }) async {

    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    // Check session duration
    if (durationMinutes < 30 ||
        durationMinutes > 240 ||
        durationMinutes % 30 != 0) {

      throw Exception('Invalid session duration.');
    }

    // Check selected time
    if (sessionStart.minute != 0 &&
        sessionStart.minute != 30) {

      throw Exception('Invalid session time.');
    }

    if (sessionStart.isBefore(DateTime.now())) {
      throw Exception('Please select a future time.');
    }

    // Create all required 30-minute blocks
    List<DateTime> blocks = [];

    for (int i = 0; i < durationMinutes ~/ 30; i++) {

      blocks.add(
        sessionStart.add(Duration(minutes: i * 30)),
      );
    }

    final studentRef =
    _db.collection('users').doc(user.uid);

    final tutorRef =
    _db.collection('tutors').doc(tutorId);

    final bookingRef =
    _db.collection('bookings').doc();

    final slotCollection =
    tutorRef.collection('slotReservations');

    // Create unique references for every block
    final slotRefs = blocks.map((block) {

      final blockId =
          'block_${block.toUtc().millisecondsSinceEpoch}';

      return slotCollection.doc(blockId);

    }).toList();

    final reservationIds =
    slotRefs.map((ref) => ref.id).toList();

    // Run the entire booking as one transaction
    return await _db.runTransaction<String>((transaction) async {

      // Read student and tutor
      final studentDoc = await transaction.get(studentRef);

      final tutorDoc = await transaction.get(tutorRef);

      // Read all reservation documents
      List<DocumentSnapshot<Map<String, dynamic>>> slotDocs = [];

      for (final ref in slotRefs) {

        slotDocs.add(await transaction.get(ref));
      }

      if (!studentDoc.exists ||
          studentDoc.data()?['role'] != 'student') {

        throw Exception('Only students can make bookings.');
      }

      if (!tutorDoc.exists) {
        throw Exception('Tutor profile not found.');
      }

      final tutorData = tutorDoc.data()!;

      if (tutorData['isAvailable'] != true) {
        throw Exception('This tutor is currently unavailable.');
      }

      // Check teaching mode
      if (isOnline && tutorData['teachesOnline'] != true) {
        throw Exception('Online teaching is unavailable.');
      }

      if (!isOnline && tutorData['teachesAtHome'] != true) {
        throw Exception('Home teaching is unavailable.');
      }

      // Check weekly availability
      final weeklySlots = Map<String, dynamic>.from(
        tutorData['availabilitySlots'] ?? {},
      );

      for (final block in blocks) {

        final daySlots =
        weeklySlots[block.weekday.toString()];

        final availableHours = (daySlots is List ? daySlots : [])
            .whereType<num>()
            .map((hour) => hour.toInt())
            .toSet();

        if (!availableHours.contains(block.hour)) {
          throw Exception(
            'Tutor is not available for the selected time.',
          );
        }
      }

      // Check for existing reservations
      for (final slotDoc in slotDocs) {

        if (slotDoc.exists) {

          throw Exception(
            'This time has already been booked. Please select another time.',
          );
        }
      }

      // All checks passed. Save the booking.
      transaction.set(bookingRef, {

        'studentId': user.uid,
        'studentName':
        studentDoc.data()?['fullName'] ?? 'Student',

        'tutorId': tutorId,
        'tutorName': tutorName,

        'subject': subject,

        'sessionStart': Timestamp.fromDate(sessionStart),

        'durationMinutes': durationMinutes,

        'isOnline': isOnline,

        'price': price,
        'serviceFee': serviceFee,
        'totalFee': totalFee,

        'status': 'pending',

        'reservationIds': reservationIds,

        'createdAt': FieldValue.serverTimestamp(),

      });

      // Reserve every 30-minute block
      for (int i = 0; i < blocks.length; i++) {

        transaction.set(slotRefs[i], {

          'bookingId': bookingRef.id,
          'tutorId': tutorId,
          'blockStart': Timestamp.fromDate(blocks[i]),
          'createdAt': FieldValue.serverTimestamp(),

        });
      }

      return bookingRef.id;
    });
  }

  Future<Map<String, dynamic>> getTutorAvailability(
      String tutorId) async {

    final result = await _db
        .collection('tutors')
        .doc(tutorId)
        .get();

    if (!result.exists) {
      throw Exception('Tutor profile not found.');
    }

    return result.data()!;
  }

  Future<Set<int>> getReservedBlocks(
      String tutorId,
      DateTime date,
      ) async {

    final result = await _db
        .collection('tutors')
        .doc(tutorId)
        .collection('slotReservations')
        .get();

    Set<int> reservedBlocks = {};

    for (var doc in result.docs) {

      final data = doc.data();

      final timestamp = data['blockStart'];

      if (timestamp is! Timestamp) {
        continue;
      }

      final block = timestamp.toDate().toLocal();

      // Only get reservations for the selected date
      if (block.year == date.year &&
          block.month == date.month &&
          block.day == date.day) {

        reservedBlocks.add(
          block.toUtc().millisecondsSinceEpoch,
        );
      }
    }

    return reservedBlocks;
  }

}
