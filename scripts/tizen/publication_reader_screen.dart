// Keep TV packaging on the native reader without the desktop PDFium hook.
import 'package:flutter/material.dart';
import 'package:plezy/screens/sources/living_room_publication_screen.dart';
import 'package:plezy/sources/source_models.dart';

class PublicationReaderScreen extends StatelessWidget {
  const PublicationReaderScreen({super.key, required this.entry, required this.file});

  final SourceEntry entry;
  final PublicationFile file;

  @override
  Widget build(BuildContext context) => LivingRoomPublicationScreen(entry: entry, file: file);
}
