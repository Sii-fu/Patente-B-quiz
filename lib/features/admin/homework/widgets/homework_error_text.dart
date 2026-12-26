import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../l10n/app_localizations.dart';

/// Text an admin can act on, instead of a raw exception.
String homeworkErrorText(BuildContext context, Object error) =>
    error is PostgrestException
        ? error.message
        : AppLocalizations.of(context)!.adminLoadFailed;
