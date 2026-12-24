import '../../items/domain/item_draft.dart';

/// What the user asked for, before anything is saved.
sealed class CaptureAction {
  const CaptureAction();
}

class CreateItem extends CaptureAction {
  const CreateItem(this.draft, {this.workspaceName});

  final ItemDraft draft;

  /// The workspace that was named. It may not exist yet.
  final String? workspaceName;
}

class CreateWorkspace extends CaptureAction {
  const CreateWorkspace(this.name);

  final String name;
}

enum DeleteKind { item, workspace }

/// Always needs a tap, after the user has seen what would go.
class DeleteByName extends CaptureAction {
  const DeleteByName(this.kind, this.name, {this.otherwise});

  final DeleteKind kind;
  final String name;

  /// What the words mean if nothing has this name: "cancel the subscription"
  /// is a task.
  final Understanding? otherwise;
}

/// A question, or something AURA cannot do.
class NotAnAction extends CaptureAction {
  const NotAnAction();
}

/// Said to someone who wants to be reminded of a day whose morning is over.
const noReminderToday =
    'Choose a time. Without one, no reminder will come today.';

/// An action, and how far it can be trusted.
class Understanding {
  const Understanding(this.action, {required this.isSure, this.notice});

  final CaptureAction action;

  /// Nothing was guessed, so it can be saved without asking first.
  final bool isSure;

  /// Something the user should know, such as why AI was not used.
  final String? notice;
}
