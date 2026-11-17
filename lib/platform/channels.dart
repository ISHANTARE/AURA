export 'platform_channel_error.dart';

/// Platform channel name constants for AURA native Android integration.
abstract class AuraChannels {
  static const String overlayMethod = 'aura/overlay';
  static const String speechMethod = 'aura/speech';
  static const String speechPartialEvent = 'aura/speech/partial';
  static const String speechAudioLevelEvent = 'aura/speech/audioLevel';
  static const String dndMethod = 'com.aura.aura/dnd';
  static const String dndEvent = 'com.aura.aura/dnd_events';
  static const String shareMethod = 'aura/share';
}
