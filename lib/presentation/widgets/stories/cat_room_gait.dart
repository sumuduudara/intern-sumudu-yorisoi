import 'cat_grounded_rig.dart';

const catRoomVisualScale = .75;
// Original six × 250 ms timing, now a continuous lateral four-beat gait.
const catWalkCycleSeconds = 1.5;
const catWalkStride =
    catRigStridePixels * .45 * catRoomVisualScale / catRigHeight;
const catWalkSpeed = catWalkStride / catWalkCycleSeconds;
const catWalkRamp = .08;
