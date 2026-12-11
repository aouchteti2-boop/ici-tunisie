import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef DbRow = Map<String, dynamic>;

/// Les valeurs viennent de --dart-define (voir README), jamais écrites dans le code.
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
}

SupabaseClient get supabase => Supabase.instance.client;

/// Pour afficher un message sans contexte (ex. le panier refuse un produit de sa propre boutique)
final rootMessenger = GlobalKey<ScaffoldMessengerState>();
