import 'package:flutter/material.dart';

class AppRadius {
  static const double sm = 6.0; // Small inputs
  static const double md = 8.0; // Standard inputs, buttons
  static const double lg = 12.0; // Cards, modals
  static const double xl = 16.0; // Large bottom sheets
  static const double pill = 999.0; // Pill buttons, chips

  // Border Radius helpers
  static final BorderRadius smBorder = BorderRadius.circular(sm);
  static final BorderRadius mdBorder = BorderRadius.circular(md);
  static final BorderRadius lgBorder = BorderRadius.circular(lg);
  static final BorderRadius xlBorder = BorderRadius.circular(xl);
  static final BorderRadius pillBorder = BorderRadius.circular(pill);
}
