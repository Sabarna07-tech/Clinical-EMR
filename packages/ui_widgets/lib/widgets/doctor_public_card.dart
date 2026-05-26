import 'dart:convert';

import 'package:clinic_domain/models/clinic.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:flutter/material.dart';

class DoctorPublicCard extends StatelessWidget {
  final Doctor doctor;
  final Clinic? clinic;
  final VoidCallback? onTap;

  const DoctorPublicCard({
    super.key,
    required this.doctor,
    this.clinic,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Parse language list
    List<String> languages = [];
    try {
      final decoded = jsonDecode(doctor.languagesSupported);
      if (decoded is List) {
        languages = decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Profile Photo Placeholder
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Theme.of(
                      context,
                    ).primaryColor.withValues(alpha: 0.1),
                    child:
                        doctor.profilePhotoPath != null &&
                            doctor.profilePhotoPath!.isNotEmpty
                        ? const Icon(
                            Icons.person,
                            size: 32,
                          ) // In a real app, use Image.file/network
                        : Text(
                            doctor.displayName.isNotEmpty
                                ? doctor.displayName[0].toUpperCase()
                                : 'D',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).primaryColor,
                            ),
                          ),
                  ),
                  const SizedBox(width: 16),

                  // Main Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doctor.displayName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          doctor.qualification,
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            doctor.specializationLabel,
                            style: TextStyle(
                              color: Theme.of(context).primaryColor,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Optional experience badge
                  if (doctor.yearsOfExperience != null &&
                      doctor.yearsOfExperience! > 0)
                    Column(
                      children: [
                        Text(
                          '${doctor.yearsOfExperience}+',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const Text('Years', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                ],
              ),

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),

              // Clinic Info
              if (clinic != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_hospital,
                        size: 16,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          clinic!.clinicName,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      if (clinic!.city != null && clinic!.city!.isNotEmpty)
                        Text(
                          clinic!.city!,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),

              // Location / Address
              if (clinic != null &&
                  clinic!.mapDisplayAddress != null &&
                  clinic!.mapDisplayAddress!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 16,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          clinic!.mapDisplayAddress!,
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 13,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

              // Bottom tags row (Consultation modes, languages)
              Row(
                children: [
                  if (doctor.consultationModes.contains('in_person') ||
                      doctor.consultationModes == 'both')
                    _buildTag(context, Icons.person, 'In-clinic'),
                  if (doctor.consultationModes == 'both')
                    const SizedBox(width: 8),
                  if (doctor.consultationModes.contains('teleconsult') ||
                      doctor.consultationModes == 'both')
                    _buildTag(context, Icons.videocam, 'Video Visit'),

                  const Spacer(),

                  if (languages.isNotEmpty)
                    Row(
                      children: [
                        Icon(
                          Icons.language,
                          size: 14,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          languages.take(2).join(', ') +
                              (languages.length > 2
                                  ? ' +${languages.length - 2}'
                                  : ''),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              if (doctor.professionalBio.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  doctor.professionalBio,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(BuildContext context, IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Theme.of(context).primaryColor),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).primaryColor,
          ),
        ),
      ],
    );
  }
}
