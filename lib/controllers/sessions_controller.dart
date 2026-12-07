import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:my_app/models/student_session_model.dart';
import 'package:my_app/services/session_service.dart';

class SessionsController extends GetxController {

  final tabs = ['Pending', 'Confirmed', 'Completed'];

  final selectedTab = 0.obs;

  final sessions = <StudentSessionModel>[].obs;

  final isLoading = true.obs;

  final errorMessage = ''.obs;


  @override
  void onInit() {
    super.onInit();
    loadSessions();
  }


  // Load sessions from Firebase
  Future<void> loadSessions() async {

    isLoading.value = true;
    errorMessage.value = '';

    try {

      List<StudentSessionModel> result =
      await SessionService().getStudentSessions();

      sessions.assignAll(result);

    } catch (e) {

      errorMessage.value = 'Unable to load your sessions.';

      debugPrint(e.toString());

    }

    isLoading.value = false;
  }


  StudentSessionStatus get _currentStatus {

    if (selectedTab.value == 0) {
      return StudentSessionStatus.pending;
    }

    if (selectedTab.value == 1) {
      return StudentSessionStatus.confirmed;
    }

    return StudentSessionStatus.completed;
  }


  void selectTab(int index) {
    selectedTab.value = index;
  }


  List<StudentSessionModel> get currentSessions {

    final list = sessions
        .where((s) => s.status == _currentStatus)
        .toList();

    list.sort((a, b) => a.start.compareTo(b.start));

    return list;
  }


  int get confirmedCount {

    return sessions
        .where((s) => s.status == StudentSessionStatus.confirmed)
        .length;
  }


  String get sectionLabel {

    return selectedTab.value == 2
        ? 'PAST SESSIONS'
        : 'UPCOMING';
  }


  // Add a newly created booking to the current list
  void addSession(StudentSessionModel session) {

    sessions.removeWhere((s) => s.id == session.id);

    sessions.add(session);
  }


  // Cancellation will be connected to Firebase later
  void cancelSession(String id) {

    Get.snackbar(
      'Not available yet',
      'Booking cancellation will be added in a later step.',
    );
  }


  void joinSession(StudentSessionModel session) {

    Get.snackbar(
      'Joining',
      'Opening session with ${session.tutorName}...',
    );
  }


  void viewDetails(StudentSessionModel session) {

    Get.snackbar(
      'Details',
      '${session.subject} with ${session.tutorName}',
    );
  }


  void bookAgain(StudentSessionModel session) {

    Get.snackbar(
      'Book again',
      'Booking ${session.tutorName} again...',
    );
  }
}
