import 'package:flutter/material.dart';
import 'app/app.dart';
import 'app/widgets/friendly_error_widget.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FriendlyErrorWidget.install();
  runApp(const SmartHorizonsApp());
}
