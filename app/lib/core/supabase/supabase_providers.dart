import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Single access point to the Supabase client so tests can override it.
final supabaseClientProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);
