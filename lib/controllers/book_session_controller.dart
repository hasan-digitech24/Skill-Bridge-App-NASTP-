import 'package:flutter/material.dart';
import 'package:my_app/models/availability_model.dart';
import 'package:my_app/services/booking_service.dart';
import 'package:get/get.dart';
import 'package:my_app/controllers/sessions_controller.dart';
import 'package:my_app/controllers/student_nav_controller.dart';
import 'package:my_app/models/explore_tutor_model.dart';
import 'package:my_app/models/student_session_model.dart';
import 'package:my_app/routes/app_routes.dart';
import 'package:my_app/utils/date_helper.dart';

class BookSessionController extends GetxController {
  late final ExploreTutorModel tutor;
  late final List<DateTime> dates; // next 7 days

  final slots = AvailabilityModel.hours.map((hour) {
    return TimeOfDay(hour: hour, minute: 0);
  }).toList();

  // ---------- Selected values ----------
  final selectedDateIndex = 0.obs;
  final selectedSlot = (-1).obs; // -1 = nothing selected yet
  final isOnline = true.obs;
  final hours = 1.0.obs;
  final isSaving = false.obs;
  final serviceFee = 2.5;
  final isLoadingAvailability = true.obs;

  final availabilityError = ''.obs;

  Set<int> availableHours = {};
  Set<int> reservedBlocks = {};

  @override
  void onInit() {
    super.onInit();

    final args = Get.arguments;
    if (args is ExploreTutorModel) {
      tutor = args;
    } else {
      tutor = const ExploreTutorModel(
        id: 'demo',
        name: 'Maya Chen',
        subject: 'Flutter Development',
        category: 'Flutter',
        image: 'assets/png/maya.png',
        rating: 4.9,
        reviews: 128,
        price: 32,
      );
    }

    final today = DateHelper.dateOnly(DateTime.now());
    dates = List.generate(
      7,
      (i) => DateTime(today.year, today.month, today.day + i),
    );
    loadAvailability();
  }

  // ---------- Date ----------
  DateTime get selectedDate => dates[selectedDateIndex.value];

  String get monthLabel =>
      '${DateHelper.monthFull(selectedDate)} ${selectedDate.year}';

  void selectDate(int index) {

    selectedDateIndex.value = index;

    selectedSlot.value = -1;

    loadAvailability();
  }

  // ---------- Time ----------
  String slotLabel(int index) {
    final t = slots[index];
    return DateHelper.time12(DateTime(2000, 1, 1, t.hour, t.minute));
  }


  bool isBooked(int index) {

    if (isLoadingAvailability.value) {
      return true;
    }

    if (availabilityError.value.isNotEmpty) {
      return true;
    }

    final slot = slots[index];

    final start = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      slot.hour,
      slot.minute,
    );

    // Calculate required 30-minute blocks
    final blocksNeeded = (hours.value * 2).round();

    for (int i = 0; i < blocksNeeded; i++) {

      final block = start.add(
        Duration(minutes: i * 30),
      );

      // Check tutor's availability
      if (!availableHours.contains(block.hour)) {
        return true;
      }

      // Check Firestore reservations
      final blockId =
          block.toUtc().millisecondsSinceEpoch;

      if (reservedBlocks.contains(blockId)) {
        return true;
      }
    }

    // Check if time has already passed
    return start.isBefore(DateTime.now());
  }


  void selectSlot(int index) {
    if (isBooked(index)) return;
    selectedSlot.value = index;
  }

  String get timezoneLabel {
    final offset = DateTime.now().timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    return 'GMT$sign${offset.inHours.abs()}';
  }

  // ---------- Mode & duration ----------
  void setMode(int index) => isOnline.value = index == 0;

  void increaseHours() {
    if (hours.value < 4) hours.value += 0.5;
  }

  void decreaseHours() {
    if (hours.value > 1) hours.value -= 0.5;
  }

  String get hoursNumber => hours.value == hours.value.roundToDouble()
      ? '${hours.value.round()}'
      : '${hours.value}';

  String get durationText => '$hoursNumber hr';

  // ---------- Fees ----------
  double get sessionFee => tutor.price * hours.value;

  double get total => sessionFee + serviceFee;

  String get feeLabel =>
      '\$${tutor.price.round()} x $hoursNumber ${hours.value == 1 ? 'hour' : 'hours'}';

  Future<void> loadAvailability() async {

    isLoadingAvailability.value = true;

    availabilityError.value = '';

    availableHours.clear();

    try {

      // Get tutor availability from Firebase
      final data = await BookingService()
          .getTutorAvailability(tutor.id);

      // Check if tutor is available
      if (data['isAvailable'] == true) {

        final weeklySlots =
        Map<String, dynamic>.from(
          data['availabilitySlots'] ?? {},
        );

        // Get selected day's available hours
        final daySlots =
        weeklySlots[selectedDate.weekday.toString()];

        if (daySlots is List) {

          for (final hour in daySlots) {

            if (hour is num) {
              availableHours.add(hour.toInt());
            }

          }
        }
      }
      // Get already reserved time blocks
      reservedBlocks.clear();

      reservedBlocks.addAll(
        await BookingService().getReservedBlocks(
          tutor.id,
          selectedDate,
        ),
      );

    } catch (e) {

      availabilityError.value =
      'Unable to load tutor availability.';

      debugPrint(e.toString());

    }

    isLoadingAvailability.value = false;
  }

  Future<void> confirmBooking() async {

    if (isSaving.value) return;

    // Check selected time
    if (selectedSlot.value == -1) {
      Get.snackbar('Pick a time', 'Please choose a time slot first.');
      return;
    }

    // Don't allow demo tutor bookings
    if (tutor.id == 'demo') {
      Get.snackbar('Error', 'Please select a real tutor.');
      return;
    }

    // Check teaching mode
    if (isOnline.value && !tutor.isOnline) {
      Get.snackbar('Unavailable', 'This tutor does not teach online.');
      return;
    }

    if (!isOnline.value && !tutor.isHome) {
      Get.snackbar('Unavailable', 'This tutor does not teach at home.');
      return;
    }

    final date = selectedDate;
    final slot = slots[selectedSlot.value];

    final start = DateTime(
      date.year,
      date.month,
      date.day,
      slot.hour,
      slot.minute,
    );

    isSaving.value = true;

    try {

      // Save booking to Firebase
      String bookingId = await BookingService().createBooking(

        tutorId: tutor.id,
        tutorName: tutor.name,
        subject: tutor.subject,

        sessionStart: start,

        durationMinutes: (hours.value * 60).round(),

        isOnline: isOnline.value,

        price: sessionFee,
        serviceFee: serviceFee,
        totalFee: total,

      );

      // Create local session for immediate display
      final session = StudentSessionModel(

        id: bookingId,
        tutorName: tutor.name,
        subject: tutor.subject,
        image: tutor.image,

        start: start,

        durationMinutes: (hours.value * 60).round(),

        isOnline: isOnline.value,

        fee: total,

        status: StudentSessionStatus.pending,

      );

      // Add to existing sessions controller
      final sessionsController = Get.isRegistered<SessionsController>()
          ? Get.find<SessionsController>()
          : Get.put(SessionsController());

      sessionsController.addSession(session);

      sessionsController.selectTab(0);

      // Return to student home
      Get.until(
            (route) => route.settings.name == AppRoutes.studentHome,
      );

      Get.find<StudentShellController>().changeTab(1);

      Get.snackbar(
        'Request sent',
        'Waiting for ${tutor.name} to confirm.',
      );

    } catch (e) {

      debugPrint('Booking Error: $e');

      Get.snackbar(
        'Booking Failed',
        'Unable to send booking request. Please try again.',
      );

    } finally {

      isSaving.value = false;
    }
  }

}