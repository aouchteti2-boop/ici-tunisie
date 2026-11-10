import 'package:flutter/material.dart';

/// Les catégories stockent le nom de l'icône dans la base ; on le convertit ici.
IconData iconFor(String? name) {
  switch (name) {
    case 'plumbing': return Icons.plumbing;
    case 'electrical_services': return Icons.electrical_services;
    case 'ac_unit': return Icons.ac_unit;
    case 'cleaning_services': return Icons.cleaning_services;
    case 'build': return Icons.build;
    case 'format_paint': return Icons.format_paint;
    case 'carpenter': return Icons.carpenter;
    case 'lock': return Icons.lock;
    case 'yard': return Icons.yard;
    case 'local_shipping': return Icons.local_shipping;
    case 'delivery_dining': return Icons.delivery_dining;
    case 'computer': return Icons.computer;
    case 'kitchen': return Icons.kitchen;
    case 'spa': return Icons.spa;
    case 'photo_camera': return Icons.photo_camera;
    case 'school': return Icons.school;
    case 'directions_car': return Icons.directions_car;
    case 'home_repair_service': return Icons.home_repair_service;
    case 'construction': return Icons.construction;
    default: return Icons.more_horiz;
  }
}
