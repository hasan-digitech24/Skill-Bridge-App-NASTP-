import 'package:my_app/models/explore_tutor_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:my_app/models/tutor_model.dart';

class TutorService {

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> saveTutorProfile(TutorModel tutor) async {

    // Get logged-in tutor
    User? user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    // Save availability slots
    Map<String, dynamic> slots = {};

    tutor.availability.slots.forEach((day, hours) {
      slots[day.toString()] = hours.toList();
    });

    // Save tutor information
    await _db.collection('tutors').doc(user.uid).set({

      'userId': user.uid,
      'name': tutor.name,
      'designation': tutor.designation,
      'about': tutor.about,
      'hourlyRate': tutor.hourlyRate,
      'currencySymbol': tutor.currencySymbol,

      'subjects': tutor.subjects.map((s) => s.name).toList(),

      'teachesOnline': tutor.teachesOnline,
      'teachesAtHome': tutor.teachesAtHome,

      'isAvailable': tutor.availability.isOn,
      'availabilitySlots': slots,

      // Verification must be handled separately.
      'isVerified': false,

      'updatedAt': FieldValue.serverTimestamp(),

    }, SetOptions(merge: true));
  }


  Future<List<ExploreTutorModel>> getTutors() async {

    // Get all tutors from Firestore
    final result = await _db.collection('tutors').get();

    List<ExploreTutorModel> tutorList = [];

    for (var doc in result.docs) {

      final data = doc.data();

      List<String> subjects =
      List<String>.from(data['subjects'] ?? []);

      String subject = subjects.isEmpty
          ? (data['designation'] ?? 'General Tutoring')
          : subjects.join(', ');

      // Decide tutor category
      String category = 'Other';

      String subjectText = subjects.join(' ').toLowerCase();

      if (subjectText.contains('flutter') ||
          subjectText.contains('dart')) {
        category = 'Flutter';
      } else if (subjectText.contains('math')) {
        category = 'Math';
      } else if (subjectText.contains('physics')) {
        category = 'Physics';
      } else if (subjectText.contains('english')) {
        category = 'English';
      }

      // Create tutor object
      ExploreTutorModel tutor = ExploreTutorModel(

        id: doc.id,

        name: data['name'] ?? 'Tutor',

        subject: subject,

        category: category,

        // Temporary image until profile image uploading
        // is implemented.
        image: 'assets/png/app_icon.png',

        rating: (data['rating'] as num?)?.toDouble() ?? 0,

        reviews: (data['reviews'] as num?)?.toInt() ?? 0,

        price: (data['hourlyRate'] as num?)?.toDouble() ?? 0,

        isOnline: data['teachesOnline'] ?? false,

        isHome: data['teachesAtHome'] ?? false,

        availableIn: data['isAvailable'] == true ? 0 : 99,

        isVerified: data['isVerified'] == true,

      );

      tutorList.add(tutor);
    }

    return tutorList;
  }

}
