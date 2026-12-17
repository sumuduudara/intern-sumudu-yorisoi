import 'package:flutter/material.dart';

/// Cat-only tokens and reference-space geometry. Other rooms retain their UI.
const catFinalAssetPath = 'assets/images/story_list/cat_room_final/';
const catSceneAspect = 941 / 1000;
const catCanvas = Color(0xFFF9E6DE);
const catCard = Color(0xFFFFFCFA);
const catInk = Color(0xFF654E45);
const catMuted = Color(0xFF9B8279);
const catRose = Color(0xFFCA8C98);
const catTrack = Color(0xFFEEDBD8);
const catPlayTop = Color(0xFFDEA0AC);
const catPlayBottom = Color(0xFFC27E8C);

// Layers use visible object bounds; normalized to the 941 x 1000 room crop.
const catBedBounds = Rect.fromLTWH(.69, .515, .31, .275);
const catSeatBounds = Rect.fromLTWH(.035, .60, .335, .215);
const catBedLanding = Offset(.82, .735);
const catSeatLanding = Offset(.20, .775);
const catFloorY = .86;
