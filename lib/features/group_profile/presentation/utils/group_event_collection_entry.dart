import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';

/// Reader context for an event's recitation collections: every text of every
/// one on one page, top to bottom, with the Sections pill to jump between
/// them, the way a plan task with several texts reads. With more than one
/// collection the table of contents heads each one's texts with its name.
///
/// Carries the event so the reader can follow the live recitation; the
/// event's room decides when it does. Finish completes every chant, as it
/// does a combined plan task. [readOnly] opens it before joining: with no
/// collection id, nothing is marked complete.
///
/// [completionOf] is a collection's chants done today. Every one of
/// [collections] must have at least one item, and there must be one.
NavigationContext groupEventCollectionNavigationContext({
  required String eventId,
  required String groupId,
  required List<GroupRecitationCollection> collections,
  required GroupRecitationCollectionCompletionState Function(
    String collectionId,
  )
  completionOf,
  String? groupName,
  bool readOnly = false,
}) {
  final first = collections.first;
  final several = collections.length > 1;
  final item = PlanTextItem.sources(
    sources: [
      for (final collection in collections)
        for (final chant in collection.items)
          PlanSourceRef(
            textId: chant.textId,
            subtaskId: chant.id,
            isCompleted:
                !readOnly && completionOf(collection.id).isCompleted(chant.id),
            // Each chant keeps its own language; a mixed collection must not
            // load later chants in the first one's language.
            language: chant.language,
            collectionId: several && !readOnly ? collection.id : null,
            collectionName: several ? collection.name : null,
          ),
    ],
    title: first.name,
    language: first.items.first.language,
  );
  return NavigationContext(
    source: NavigationSource.groupRecitationCollection,
    planTextItems: [item],
    currentTextIndex: 0,
    groupId: groupId,
    groupTitle: groupName,
    collectionId: readOnly ? null : first.id,
    collectionImageUrl: first.imageUrl,
    language: first.items.first.language,
    eventId: eventId,
  );
}
