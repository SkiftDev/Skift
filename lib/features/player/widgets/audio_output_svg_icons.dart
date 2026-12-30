import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/audio_output_service.dart';

/// Specific physical hardware silhouette inferred from an [AudioOutputDevice]'s
/// connection kind and real hardware name (e.g. "JBL Wave Beam 2" -> earbuds,
/// "Sony WH-1000XM5" -> over-ear headphones, "JBL Flip 6" -> portable speaker).
enum AudioOutputVisualForm {
  earbuds,
  headphones,
  portableSpeaker,
  carAudio,
  phone,
  usbDac,
  wiredHeadphones,
  hdmiDisplay,
  genericOutput;

  static AudioOutputVisualForm detect(AudioOutputDevice device) {
    final lower = '${device.name} ${device.subtitle}'.toLowerCase();
    switch (device.kind) {
      case AudioOutputDeviceKind.speaker:
        return AudioOutputVisualForm.phone;
      case AudioOutputDeviceKind.usb:
        return AudioOutputVisualForm.usbDac;
      case AudioOutputDeviceKind.wired:
        return AudioOutputVisualForm.wiredHeadphones;
      case AudioOutputDeviceKind.hdmi:
        return AudioOutputVisualForm.hdmiDisplay;
      case AudioOutputDeviceKind.bluetooth:
        if (_matchesAny(lower, _carHints)) {
          return AudioOutputVisualForm.carAudio;
        }
        if (_matchesAny(lower, _speakerHints)) {
          return AudioOutputVisualForm.portableSpeaker;
        }
        if (_matchesAny(lower, _earbudHints)) {
          return AudioOutputVisualForm.earbuds;
        }
        if (_matchesAny(lower, _headphoneHints)) {
          return AudioOutputVisualForm.headphones;
        }
        return AudioOutputVisualForm.earbuds;
      case AudioOutputDeviceKind.other:
        return AudioOutputVisualForm.genericOutput;
    }
  }

  static bool _matchesAny(String haystack, List<String> needles) {
    for (final n in needles) {
      if (haystack.contains(n)) return true;
    }
    return false;
  }

  static const List<String> _earbudHints = [
    'bud',
    'beam',
    'pod',
    'airpod',
    'ear',
    'tws',
    'dot',
    'freebud',
    'wf-',
    'tune flex',
    'live free',
    'wave ',
    'vibe ',
    'nc ',
    'liberty',
    'space a',
    'linkbuds',
    'encos',
    'enco',
    'redmi',
    'realme',
    'nothing ear',
    'beats fit',
    'powerbeats',
  ];

  static const List<String> _headphoneHints = [
    'wh-',
    'xm',
    'headphone',
    'headset',
    'quietcomfort',
    'qc35',
    'qc45',
    'qc ultra',
    'studio',
    'solo',
    'max',
    'momentum',
    'major',
    'crusher',
    'space q',
    'life q',
    'q30',
    'q35',
    'q45',
    'tune 5',
    'tune 7',
    'live 6',
    'live 7',
    'tour one',
    'arctis',
    'cloud ',
    'hd ',
    'ath-',
    'dt ',
    'sennheiser',
  ];

  static const List<String> _speakerHints = [
    'flip',
    'charge',
    'boombox',
    'xtreme',
    'clip ',
    'go 2',
    'go 3',
    'go 4',
    'partybox',
    'pulse ',
    'soundlink',
    'revolve',
    'speaker',
    'soundbar',
    'sonos',
    'homepod',
    'echo',
    'nest audio',
    'marshall',
    'stanmore',
    'acton',
    'emberton',
    'megaboom',
    'wonderboom',
    'boom ',
    'pill',
    'onyx',
    'aura studio',
    'harman',
    'bose',
    'srs-',
    'xb',
  ];

  static const List<String> _carHints = [
    'car',
    'auto',
    'honda',
    'toyota',
    'ford',
    'bmw',
    'audi',
    'mercedes',
    'tesla',
    'mazda',
    'hyundai',
    'kia',
    'nissan',
    'subaru',
    'volkswagen',
    'sync',
    'uconnect',
    'handsfree',
    'mycar',
    'carplay',
  ];
}

enum AudioOutputActionGlyph {
  refresh,
  pairBluetooth,
  systemOutput,
  volumeMute,
  volumeLow,
  volumeHigh,
  radarScan,
  switchRoute,
  preciseVolume,
}

/// Renders bespoke duotone SVG icons for the redesigned Spotify Connect-style
/// audio output experience.
class AudioOutputDeviceSvg extends StatelessWidget {
  const AudioOutputDeviceSvg({
    super.key,
    required this.form,
    this.size = 26,
    required this.color,
    this.accentOpacity = 0.22,
  });

  final AudioOutputVisualForm form;
  final double size;
  final Color color;
  final double accentOpacity;

  @override
  Widget build(BuildContext context) {
    final hex = _toHex(color);
    final fillOp = accentOpacity.toStringAsFixed(2);
    final svg = _wrapSvg(_bodyForForm(form, hex, fillOp));
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  static String _bodyForForm(
    AudioOutputVisualForm form,
    String hex,
    String fillOp,
  ) {
    switch (form) {
      case AudioOutputVisualForm.earbuds:
        // Sculpted true-wireless earbuds (pair of contoured acoustic stems + tips)
        return '''
<path d="M9.6 5.2C6.8 5.2 4.8 7.1 4.8 9.7C4.8 11.7 6.0 13.1 7.8 13.5V17.4C7.8 18.4 8.6 19.2 9.6 19.2C10.6 19.2 11.4 18.4 11.4 17.4V7.0C11.4 6.0 10.6 5.2 9.6 5.2Z" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<circle cx="8.2" cy="9.4" r="1.1" fill="$hex"/>
<path d="M14.4 5.2C17.2 5.2 19.2 7.1 19.2 9.7C19.2 11.7 18.0 13.1 16.2 13.5V17.4C16.2 18.4 15.4 19.2 14.4 19.2C13.4 19.2 12.6 18.4 12.6 17.4V7.0C12.6 6.0 13.4 5.2 14.4 5.2Z" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<circle cx="15.8" cy="9.4" r="1.1" fill="$hex"/>
<path d="M9.6 15.4V17.2M14.4 15.4V17.2" stroke="$hex" stroke-width="1.35" stroke-linecap="round" stroke-opacity="0.7"/>''';

      case AudioOutputVisualForm.headphones:
        // Flagship over-ear wireless headphones with sculpted headband & acoustic cushions
        return '''
<path d="M4.2 13.4V11.8C4.2 7.5 7.7 4.0 12.0 4.0C16.3 4.0 19.8 7.5 19.8 11.8V13.4" stroke="$hex" stroke-width="1.8" stroke-linecap="round"/>
<rect x="3.4" y="12.2" width="4.4" height="7.4" rx="2.2" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<rect x="16.2" y="12.2" width="4.4" height="7.4" rx="2.2" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<path d="M9.6 8.3C10.9 7.3 13.1 7.3 14.4 8.3" stroke="$hex" stroke-width="1.4" stroke-linecap="round" stroke-opacity="0.72"/>''';

      case AudioOutputVisualForm.portableSpeaker:
        // Cylindrical acoustic speaker cabinet with tweeter + bass woofer ring
        return '''
<rect x="5.6" y="3.2" width="12.8" height="17.6" rx="3.4" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.7"/>
<circle cx="12.0" cy="7.7" r="1.2" fill="$hex"/>
<circle cx="12.0" cy="14.5" r="3.4" fill="$hex" fill-opacity="0.16" stroke="$hex" stroke-width="1.65"/>
<circle cx="12.0" cy="14.5" r="1.05" fill="$hex"/>''';

      case AudioOutputVisualForm.carAudio:
        // Modern connected vehicle cockpit silhouette
        return '''
<path d="M5.2 12.2L6.9 7.4C7.3 6.3 8.3 5.6 9.5 5.6H14.5C15.7 5.6 16.7 6.3 17.1 7.4L18.8 12.2" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<rect x="3.8" y="11.6" width="16.4" height="5.4" rx="2.2" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<circle cx="7.4" cy="14.3" r="1.15" fill="$hex"/>
<circle cx="16.6" cy="14.3" r="1.15" fill="$hex"/>
<path d="M6.0 17.0V18.8M18.0 17.0V18.8" stroke="$hex" stroke-width="1.8" stroke-linecap="round"/>''';

      case AudioOutputVisualForm.phone:
        // Frameless modern smartphone with dynamic top pill & speaker pulse
        return '''
<rect x="6.6" y="3.2" width="10.8" height="17.6" rx="2.8" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<path d="M10.4 5.8H13.6" stroke="$hex" stroke-width="1.5" stroke-linecap="round"/>
<path d="M10.2 18.0H13.8" stroke="$hex" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.75"/>
<path d="M19.8 9.2C20.8 10.6 20.8 13.4 19.8 14.8" stroke="$hex" stroke-width="1.55" stroke-linecap="round" stroke-opacity="0.8"/>''';

      case AudioOutputVisualForm.usbDac:
        // Precision Hi-Res USB-C DAC dongle with sine-wave emblem
        return '''
<rect x="6.0" y="6.8" width="12.0" height="10.8" rx="2.6" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<path d="M9.0 6.8V4.6C9.0 3.9 9.5 3.4 10.2 3.4H13.8C14.5 3.4 15.0 3.9 15.0 4.6V6.8" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<path d="M8.8 12.2C9.6 10.2 10.4 10.2 11.2 12.2C12.0 14.2 12.8 14.2 13.6 12.2C14.2 10.7 14.7 10.7 15.2 12.2" stroke="$hex" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M12.0 17.6V20.6" stroke="$hex" stroke-width="1.75" stroke-linecap="round"/>''';

      case AudioOutputVisualForm.wiredHeadphones:
        // Studio wired monitor headphones with cable tail
        return '''
<path d="M4.6 12.8V11.2C4.6 7.1 7.9 3.8 12.0 3.8C16.1 3.8 19.4 7.1 19.4 11.2V12.8" stroke="$hex" stroke-width="1.75" stroke-linecap="round"/>
<rect x="3.8" y="11.8" width="4.0" height="6.6" rx="2.0" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<rect x="16.2" y="11.8" width="4.0" height="6.6" rx="2.0" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<path d="M5.8 18.4V19.6C5.8 20.5 6.6 21.0 7.6 21.0H11.2" stroke="$hex" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.8"/>''';

      case AudioOutputVisualForm.hdmiDisplay:
        // Cinema display + floating soundbar
        return '''
<rect x="3.2" y="4.6" width="17.6" height="11.2" rx="2.4" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<rect x="6.4" y="18.2" width="11.2" height="2.4" rx="1.2" fill="$hex" fill-opacity="0.35" stroke="$hex" stroke-width="1.35"/>''';

      case AudioOutputVisualForm.genericOutput:
        // Redesigned Spotify Connect monitor + speaker emblem
        return '''
<path d="M9.6 6.2H5.8C4.7 6.2 3.8 7.1 3.8 8.2V14.2C3.8 15.3 4.7 16.2 5.8 16.2H9.6" stroke="$hex" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.2 19.0H9.6" stroke="$hex" stroke-width="1.65" stroke-linecap="round"/>
<rect x="12.0" y="5.0" width="8.2" height="14.0" rx="2.1" fill="$hex" fill-opacity="$fillOp" stroke="$hex" stroke-width="1.65"/>
<circle cx="16.1" cy="8.5" r="0.95" fill="$hex"/>
<circle cx="16.1" cy="14.2" r="2.2" stroke="$hex" stroke-width="1.65"/>''';
    }
  }
}

/// Bespoke SVG action & control icons inside [ConnectDeviceSheet].
class AudioOutputActionSvg extends StatelessWidget {
  const AudioOutputActionSvg({
    super.key,
    required this.glyph,
    this.size = 18,
    required this.color,
  });

  final AudioOutputActionGlyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final hex = _toHex(color);
    return SvgPicture.string(
      _wrapSvg(_bodyForGlyph(glyph, hex)),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  static String _bodyForGlyph(AudioOutputActionGlyph glyph, String hex) {
    switch (glyph) {
      case AudioOutputActionGlyph.refresh:
        // Crisp iOS SF-Symbols-style clockwise circular refresh arrow
        return '''
<path d="M19.2 12.2A7.2 7.2 0 1 1 16.9 6.9L19.0 8.8" stroke="$hex" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M19.0 4.8V8.9H14.9" stroke="$hex" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

      case AudioOutputActionGlyph.pairBluetooth:
        return '''
<path d="M7.2 8.2L15.4 15.6L11.4 19.6V4.4L15.4 8.4L7.2 15.8" stroke="$hex" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M18.2 9.4C19.4 10.8 19.4 13.2 18.2 14.6" stroke="$hex" stroke-width="1.6" stroke-linecap="round" stroke-opacity="0.72"/>''';

      case AudioOutputActionGlyph.systemOutput:
        // Sleek concentric broadcast / system audio route icon
        return '''
<path d="M6.4 17.6C4.2 15.4 4.2 11.4 6.4 9.2M17.6 9.2C19.8 11.4 19.8 15.4 17.6 17.6" stroke="$hex" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.72"/>
<path d="M9.0 15.2C7.8 14.0 7.8 12.0 9.0 10.8M15.0 10.8C16.2 12.0 16.2 14.0 15.0 15.2" stroke="$hex" stroke-width="1.65" stroke-linecap="round"/>
<circle cx="12.0" cy="13.0" r="1.6" fill="$hex"/>
<path d="M9.4 19.6L12.0 16.4L14.6 19.6H9.4Z" fill="$hex" fill-opacity="0.24" stroke="$hex" stroke-width="1.5" stroke-linejoin="round"/>''';

      case AudioOutputActionGlyph.volumeMute:
        return '''
<path d="M4.2 9.8H7.5L12.2 5.8V18.2L7.5 14.2H4.2C3.8 14.2 3.5 13.9 3.5 13.5V10.5C3.5 10.1 3.8 9.8 4.2 9.8Z" fill="$hex" fill-opacity="0.18" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<path d="M15.8 9.8L20.2 14.2M20.2 9.8L15.8 14.2" stroke="$hex" stroke-width="1.75" stroke-linecap="round"/>''';

      case AudioOutputActionGlyph.volumeLow:
        return '''
<path d="M4.6 9.8H7.9L12.6 5.8V18.2L7.9 14.2H4.6C4.2 14.2 3.9 13.9 3.9 13.5V10.5C3.9 10.1 4.2 9.8 4.6 9.8Z" fill="$hex" fill-opacity="0.18" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<path d="M16.0 9.4C17.3 10.8 17.3 13.2 16.0 14.6" stroke="$hex" stroke-width="1.7" stroke-linecap="round"/>''';

      case AudioOutputActionGlyph.volumeHigh:
        return '''
<path d="M4.2 9.8H7.5L12.2 5.8V18.2L7.5 14.2H4.2C3.8 14.2 3.5 13.9 3.5 13.5V10.5C3.5 10.1 3.8 9.8 4.2 9.8Z" fill="$hex" fill-opacity="0.18" stroke="$hex" stroke-width="1.65" stroke-linejoin="round"/>
<path d="M15.4 9.5C16.6 10.9 16.6 13.1 15.4 14.5M18.0 7.1C20.2 9.7 20.2 14.3 18.0 16.9" stroke="$hex" stroke-width="1.7" stroke-linecap="round"/>''';

      case AudioOutputActionGlyph.radarScan:
        return '''
<circle cx="12.0" cy="12.0" r="8.2" stroke="$hex" stroke-width="1.5" stroke-opacity="0.35"/>
<circle cx="12.0" cy="12.0" r="4.8" stroke="$hex" stroke-width="1.55" stroke-opacity="0.72"/>
<circle cx="12.0" cy="12.0" r="1.6" fill="$hex"/>
<path d="M12.0 12.0L17.4 6.6" stroke="$hex" stroke-width="1.65" stroke-linecap="round"/>''';

      case AudioOutputActionGlyph.switchRoute:
        return '''
<path d="M7.2 8.4H17.2M14.4 5.6L17.4 8.4L14.4 11.2" stroke="$hex" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M16.8 15.6H6.8M9.6 12.8L6.6 15.6L9.6 18.4" stroke="$hex" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.72"/>''';

      case AudioOutputActionGlyph.preciseVolume:
        // Precision fine-tick volume vernier / 1% step calibrator
        return '''
<path d="M4.2 15.5V18.0M8.1 13.5V18.0M12.0 10.5V18.0M15.9 13.5V18.0M19.8 15.5V18.0" stroke="$hex" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.75"/>
<path d="M4.2 8.0H19.8" stroke="$hex" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.45"/>
<circle cx="12.0" cy="8.0" r="2.7" fill="$hex" fill-opacity="0.24" stroke="$hex" stroke-width="1.7"/>''';
    }
  }
}

String _toHex(Color c) {
  final argb = c.toARGB32();
  final rgb = argb & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

String _wrapSvg(String body) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$body</svg>';
