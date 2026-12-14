// Stored proposals for For your review, written through the emulator's owner
// REST as the background worker would (no client writes `background_tasks`).
// Row for row the tasks web's theme-shots writes for `review-backfill`,
// `review-reshelve`, `review-syllabus` and `review-reorg`, so the Flutter frame
// and the web frame are of the same proposal. Emulator only: the base URL is
// the emulator host, and the owner bearer means nothing anywhere else.
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_app/firebase_options.dart';
import 'package:flutter_app/services/api_service.dart';

Dio _rest() => Dio(BaseOptions(
      baseUrl: 'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
          '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
          '/databases/(default)/documents',
      headers: {'Authorization': 'Bearer owner'},
      validateStatus: (_) => true,
    ));

/// A Dart value as a Firestore REST value.
Map<String, Object?> _value(Object? v) => switch (v) {
      null => {'nullValue': null},
      bool b => {'booleanValue': b},
      int i => {'integerValue': '$i'},
      double d => {'doubleValue': d},
      String s => {'stringValue': s},
      DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
      List l => {
          'arrayValue': {'values': [for (final x in l) _value(x)]}
        },
      Map m => {
          'mapValue': {
            'fields': {for (final e in m.entries) '${e.key}': _value(e.value)}
          }
        },
      _ => throw ArgumentError('no REST value for $v'),
    };

/// The review shots' task ids.
const reviewTaskIds = {
  'review-backfill': 'tsk-shot-backfill',
  'review-reshelve': 'tsk-shot-reshelve',
  'review-syllabus': 'tsk-shot-syllabus',
  'review-reorg': 'tsk-shot-reorg',
  'review-split': 'tsk-shot-split',
};

Map<String, Object?> _task(String shot, String uid) {
  final now = DateTime.now();
  final common = {
    'user_id': uid,
    'status': 'awaiting_review',
    'progress': null,
    'error_message': null,
    'apply_error': null,
    'resolution': null,
    'run_id': 'run-shot',
    'stalls_at': null,
    'created_at': now,
    'updated_at': now,
    'ready_at': now,
  };
  return switch (shot) {
    'review-backfill' => {
        ...common,
        'kind': 'shelf_backfill',
        'params': <String, Object?>{},
        'capture': null,
        'subject': {
          'type': 'shelf',
          'id': 'seed-tag-recipes',
          'title': 'Recipes',
          'color': 'brick-500',
        },
        'result': {
          'tagId': 'seed-tag-recipes',
          'scanned': 9,
          'candidates': [
            {
              'documentId': 'seed-doc-article-complete',
              'title': 'Pasta Fundamentals',
              'reason': 'A technique guide to making and cooking fresh pasta.',
            },
            {
              'documentId': 'seed-doc-youtube-complete',
              'title': 'A field guide to rye',
              'reason': 'It walks through baking a rye loaf from a starter.',
            },
          ],
        },
      },
    'review-reshelve' => {
        ...common,
        'kind': 'shelf_delete',
        'params': {'reshelve': true},
        'subject': {
          'type': 'shelf',
          'id': 'gone-3',
          'title': 'Weeknight dinners',
          'color': 'brick-500',
        },
        'capture': {
          'member_count': 3,
          'unconsidered': 0,
          'deleted': true,
          'sources': [
            {'id': 'seed-doc-article-complete', 'title': 'Pasta Fundamentals'},
            {'id': 'seed-doc-pdf-complete', 'title': 'Quarterly budget'},
            {'id': 'seed-doc-youtube-complete', 'title': 'A field guide to rye'},
          ],
        },
        'result': {
          'scanned': 3,
          'shelves': 3,
          'proposals': [
            {
              'documentId': 'seed-doc-article-complete',
              'title': 'Pasta Fundamentals',
              'tagId': 'seed-tag-recipes',
              'tagTitle': 'Recipes',
              'reason': 'It is about cooking pasta.',
            },
            {
              'documentId': 'seed-doc-pdf-complete',
              'title': 'Quarterly budget',
              'tagId': 'seed-tag-finance',
              'tagTitle': 'Finance',
              'reason': 'It is a household budget.',
            },
          ],
        },
      },
    'review-syllabus' => {
        ...common,
        'kind': 'syllabus_plan',
        'params': {
          'document_id': 'seed-doc-pdf-complete',
          'document_title': 'Course syllabus',
        },
        'capture': null,
        'subject': {'type': 'program', 'id': 'shot-prog', 'title': 'Coffee course'},
        'result': {
          'programId': 'shot-prog',
          'documentId': 'seed-doc-pdf-complete',
          'notes': '',
          'units': [
            {'topic': 'Espresso extraction basics', 'startsOn': '2026-01-05'},
            {'topic': 'Sourdough hydration', 'startsOn': '2026-01-12'},
            {'topic': 'Novel structure', 'startsOn': null},
          ],
          'assessments': [
            {
              'title': 'Midterm',
              'on': '2026-02-01',
              'assessmentKind': 'exam',
              'cumulative': false,
            },
          ],
          'skipped': [
            {'label': 'Reading week', 'on': '2026-01-19', 'reason': 'no_class'},
          ],
        },
      },
    'review-reorg' => {
        ...common,
        'kind': 'reorg_plan',
        'params': <String, Object?>{},
        'capture': null,
        'subject': {
          'type': 'document',
          'id': 'seed-doc-article-complete',
          'title': 'Pasta Fundamentals',
        },
        'result': {
          'plan_id': 'shot-plan',
          'document_id': 'seed-doc-article-complete',
          'status': 'draft',
          'sections': [
            {
              'section_id': 's1',
              'title': 'Fresh dough',
              'summary': 'Flour, eggs and resting time.',
              'chunk_ids': ['a', 'b'],
              'destinations': [
                {
                  'kind': 'document',
                  'document_id': 'seed-doc-pdf-complete',
                  'title': 'Quarterly budget',
                  'confidence': 0.42,
                },
              ],
            },
            {
              'section_id': 's2',
              'title': 'Sauces',
              'summary': 'Three sauces for weeknights.',
              'chunk_ids': ['c'],
              'destinations': [
                {
                  'kind': 'document',
                  'document_id': 'seed-doc-youtube-complete',
                  'title': 'A field guide to rye',
                  'confidence': 0.61,
                },
              ],
            },
          ],
        },
      },
    // Web's `review-split` (4.102.0): the split editor, each part's name on
    // its own §35 label (UI-only at 5.114.0).
    'review-split' => {
        ...common,
        'kind': 'shelf_split',
        'params': <String, Object?>{},
        'capture': null,
        'subject': {
          'type': 'shelf',
          'id': 'seed-tag-finance',
          'title': 'Finance',
          'color': 'ink-400',
        },
        'result': {
          'tagId': 'seed-tag-finance',
          'title': 'Finance',
          'documentCount': 7,
          'rationale': 'The shelf holds household budgeting and tax paperwork.',
          'unassignedDocumentIds': ['g', 'h'],
          'parts': [
            {
              'title': 'Budgets',
              'description': 'Planning and tracking household spending.',
              'color': 'sage-500',
              'documentIds': ['a', 'b', 'c'],
            },
            {
              'title': 'Taxes',
              'description': 'Returns, deductions and filing.',
              'color': 'plum-500',
              'documentIds': ['d', 'e'],
            },
          ],
        },
      },
    _ => throw ArgumentError('no stored proposal for $shot'),
  };
}

/// Writes [shot]'s task for the signed-in reader (deleting any left first, as
/// web's shot does) and returns its id.
Future<String> putReviewTask(String shot) async {
  final id = reviewTaskIds[shot]!;
  final rest = _rest();
  await rest.delete('/background_tasks/$id');
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final r = await rest.patch('/background_tasks/$id', data: {
    'fields': {
      for (final e in _task(shot, uid).entries) e.key: _value(e.value),
    },
  });
  if (r.statusCode != 200) {
    throw StateError('background_tasks/$id: ${r.statusCode} ${r.data}');
  }
  return id;
}

Future<void> deleteReviewTask(String shot) =>
    _rest().delete('/background_tasks/${reviewTaskIds[shot]!}');
