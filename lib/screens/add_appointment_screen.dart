import 'package:flutter/material.dart';
import '../models/appointment.dart';
import '../services/database_helper.dart';
import '../services/notification_service.dart';

class AddAppointmentScreen extends StatefulWidget {
  final int patientId;
  final String patientName;
  final int? followUpFromVisitId;

  const AddAppointmentScreen({
    Key? key,
    required this.patientId,
    required this.patientName,
    this.followUpFromVisitId,
  }) : super(key: key);

  @override
  State<AddAppointmentScreen> createState() => _AddAppointmentScreenState();
}

class _AddAppointmentScreenState extends State<AddAppointmentScreen> {
  final _formKey = GlobalKey<FormState>();
  
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // If follow up, default to 7 days from now
    if (widget.followUpFromVisitId != null) {
      _selectedDate = DateTime.now().add(const Duration(days: 7));
      _reasonController.text = 'Follow-up';
    }
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime(2101),
    );
    if (pickedDate != null && pickedDate != _selectedDate) {
      setState(() {
        _selectedDate = pickedDate;
      });
    }
  }

  Future<void> _pickTime() async {
    final TimeOfDay? pickedTime = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (pickedTime != null && pickedTime != _selectedTime) {
      setState(() {
        _selectedTime = pickedTime;
      });
    }
  }

  Future<void> _saveAppointment() async {
    if (_formKey.currentState!.validate()) {
      final String dateStr =
          "${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}";
      final String timeStr =
          "${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}";

      final appointment = Appointment(
        patientId: widget.patientId,
        appointmentDate: dateStr,
        appointmentTime: timeStr,
        status: 'booked',
        reason: _reasonController.text.isEmpty ? null : _reasonController.text,
        notes: _notesController.text.isEmpty ? null : _notesController.text,
        followUpFromVisitId: widget.followUpFromVisitId,
      );

      final id = await DatabaseHelper.instance.insertAppointment(appointment);
      appointment.id = id;

      // Schedule local notification
      await NotificationService().scheduleAppointmentNotification(appointment);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appointment saved successfully')),
        );
        Navigator.pop(context, true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book Appointment'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text(
                'Patient: ${widget.patientName}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              
              // Date Picker
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Date: ${_selectedDate.toLocal().toString().split(' ')[0]}'),
                trailing: const Icon(Icons.calendar_today, color: Colors.teal),
                onTap: _pickDate,
              ),
              const Divider(),
              
              // Time Picker
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Time: ${_selectedTime.format(context)}'),
                trailing: const Icon(Icons.access_time, color: Colors.teal),
                onTap: _pickTime,
              ),
              const Divider(),

              const SizedBox(height: 16),
              TextFormField(
                controller: _reasonController,
                decoration: const InputDecoration(
                  labelText: 'Reason for Visit (optional)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.assignment),
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.note),
                ),
                maxLines: 3,
                textInputAction: TextInputAction.done,
              ),
              
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: _saveAppointment,
                icon: const Icon(Icons.save),
                label: const Text('Confirm Appointment'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  textStyle: const TextStyle(fontSize: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
