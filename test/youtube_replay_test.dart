import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';

void main() {
  const id = 'YE7VzlLtp-4';
  const page = '''<script>var ytInitialData = {
    "currentVideoEndpoint":{"watchEndpoint":{"videoId":"$id"}},
    "frameworkUpdates":{"entityBatchUpdate":{"mutations":[
      {"payload":{"macroMarkersListEntity":{"markersList":{
        "markerType":"MARKER_TYPE_HEATMAP",
        "markers":[{"startMillis":"0","intensityScoreNormalized":1}],
        "markersDecoration":{"timedMarkerDecorations":[
          {"decorationTimeMillis":555210,"label":{"runs":[{"text":"Most replayed"}]}}
        ]}
      }}}}
    ]}}
  };</script>''';
  Duration? parse(String html) =>
      DirectYtMusicClient.parseMostReplayed((html, id));

  test('uses the labeled peak even when the opening scores 1', () {
    expect(parse(page), const Duration(milliseconds: 555210));
  });

  test('never guesses from unlabeled scores or chapters', () {
    expect(parse(page.replaceFirst('Most replayed', 'Other')), isNull);
    expect(parse(page.replaceFirst('HEATMAP', 'CHAPTERS')), isNull);
    expect(parse(page.replaceFirst('555210', '-1')), isNull);
  });

  test('rejects redirects and missing watch data', () {
    expect(() => parse(page.replaceFirst(id, 'another-id')),
        throwsFormatException);
    expect(() => parse(''), throwsFormatException);
  });
}
