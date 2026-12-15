import 'package:brahma_core/brahma_core.dart';
import 'package:drift/drift.dart';

// Table names are unique across the Brahma suite: every app on an account
// reads the same change log and applies only its own tables. Vidya's all
// start with `learn_`. Dates are yyyy-MM-dd.

/// A curriculum: a goal made of courses (ERPNext's Program).
@DataClassName('Program')
class LearnPrograms extends Table with SyncedRow {
  TextColumn get title => text()();
  TextColumn get goal => text().withDefault(const Constant(''))();

  /// active | paused | done
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get started => text()();
  TextColumn get target => text().nullable()();

  /// The job role a plan from Udyoga is for ("IT Trainer"), '' otherwise.
  TextColumn get role => text().withDefault(const Constant(''))();
}

/// One course, book, certification or project inside a program.
@DataClassName('Course')
class LearnCourses extends Table with SyncedRow {
  TextColumn get programId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get provider => text().withDefault(const Constant(''))();
  TextColumn get url => text().withDefault(const Constant(''))();

  /// course | book | certification | degree | project | practice
  TextColumn get kind => text().withDefault(const Constant('course'))();

  /// planned | doing | done | dropped
  TextColumn get status => text().withDefault(const Constant('planned'))();

  /// Estimated hours to finish.
  IntColumn get hours => integer().withDefault(const Constant(0))();
  TextColumn get due => text().nullable()();
  TextColumn get finished => text().nullable()();
  TextColumn get added => text()();
}

/// A lesson or task inside a course (ERPNext's Topic).
@DataClassName('Topic')
class LearnTopics extends Table with SyncedRow {
  TextColumn get courseId => text()();
  TextColumn get title => text()();

  /// Estimated minutes.
  IntColumn get minutes => integer().withDefault(const Constant(30))();
  IntColumn get ord => integer().withDefault(const Constant(0))();

  /// The day it was finished, null while open. Stats and achievements
  /// count a topic as finished by this alone.
  TextColumn get done => text().nullable()();

  /// What the learner says about an open topic: '' (worked out from its
  /// items, see `topicStatus`), `studying` or `review`. A ticked topic is
  /// done whatever this says.
  TextColumn get status => text().withDefault(const Constant(''))();

  /// The topic's own Markdown note (a row of [LearnNotes]), '' until made.
  TextColumn get noteId => text().withDefault(const Constant(''))();

  /// Comma-separated ids of the program's criteria ([LearnCriteria.ref])
  /// this topic works towards: the "why it matters".
  TextColumn get criteria => text().withDefault(const Constant(''))();

  /// The short note given when the topic was ticked before its required
  /// items were done, '' otherwise.
  TextColumn get tickNote => text().withDefault(const Constant(''))();
}

/// One thing to study or do for a topic: a course, video, article, book,
/// practice task, quiz, interview drill or note (see study_items.dart).
/// Only links and the learner's own words are kept, never course text.
@DataClassName('StudyItem')
class LearnItems extends Table with SyncedRow {
  TextColumn get topicId => text()();

  /// course | video | article | book | practice task | quiz |
  /// interview drill | note
  TextColumn get type => text().withDefault(const Constant('article'))();
  TextColumn get title => text()();
  TextColumn get url => text().withDefault(const Constant(''))();

  /// Where it comes from: a site, channel, publisher, or "AI".
  TextColumn get source => text().withDefault(const Constant(''))();
  TextColumn get licence => text().withDefault(const Constant(''))();

  /// Estimated minutes, 0 when not known.
  IntColumn get minutes => integer().withDefault(const Constant(0))();

  /// Whether the topic is earned only once this is done.
  BoolColumn get required => boolean().withDefault(const Constant(false))();
  IntColumn get ord => integer().withDefault(const Constant(0))();

  /// The day it was done, null while open.
  TextColumn get done => text().nullable()();

  /// Where the learner stopped in a video or book ("12:30", "page 84").
  TextColumn get stoppedAt => text().withDefault(const Constant(''))();

  /// One line in the learner's words after an article or book; the text of
  /// a note item.
  TextColumn get takeaway => text().withDefault(const Constant(''))();

  /// A link to what a practice task produced.
  TextColumn get evidence => text().withDefault(const Constant(''))();

  /// The plan's stable id for the item, '' for the learner's own. A plan
  /// sent again updates the item with the same ref in place.
  TextColumn get ref => text().withDefault(const Constant(''))();

  /// More, as JSON, by type: a quiz's `questions`, a drill's `question`,
  /// `criterion`, `rubric` and `story`, a task's `instructions` and
  /// `doneWhen`. '' when there is nothing more.
  TextColumn get content => text().withDefault(const Constant(''))();

  /// The day a plan sent again without this item, '' while it is in use. A
  /// retired item is kept (with anything the learner did on it) but no
  /// longer counts towards the topic or shows as next up. Items the learner
  /// had already done are never retired.
  TextColumn get retired => text().withDefault(const Constant(''))();
}

/// What a job (or any goal) asks for, from a plan: one row per essential or
/// desirable criterion, so each can later show its own evidence.
@DataClassName('Criterion')
class LearnCriteria extends Table with SyncedRow {
  TextColumn get programId => text()();

  /// The plan's id for it ("e1"), which topics list in their criteria.
  TextColumn get ref => text()();
  TextColumn get body => text()();
  BoolColumn get essential => boolean().withDefault(const Constant(false))();

  /// skill | requirement | value | knowledge … as the sender names it.
  TextColumn get kind => text().withDefault(const Constant(''))();

  /// Where it comes from: "ESCO", "advert", "AI".
  TextColumn get source => text().withDefault(const Constant(''))();

  /// Whether the learner's CV already shows it; null when not known.
  BoolColumn get shown => boolean().nullable()();
  IntColumn get ord => integer().withDefault(const Constant(0))();
}

/// Time spent studying.
@DataClassName('StudySession')
class LearnSessions extends Table with SyncedRow {
  TextColumn get courseId => text().nullable()();

  /// The topic studied, when the time was logged on a topic page.
  TextColumn get topicId => text().nullable()();
  TextColumn get day => text()();
  IntColumn get minutes => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
}

/// A quiz, exam or self-test result.
@DataClassName('Assessment')
class LearnAssessments extends Table with SyncedRow {
  TextColumn get courseId => text().nullable()();

  /// The topic whose quiz this is, null for a test recorded by hand.
  TextColumn get topicId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get day => text()();
  RealColumn get score => real()();
  RealColumn get max => real().withDefault(const Constant(100))();

  /// The study item this result is for (an interview drill practised on
  /// its topic), null for a quiz or a test recorded by hand.
  TextColumn get itemId => text().nullable()();

  /// More about the attempt, as JSON, '' for quizzes and tests. A drill
  /// attempt keeps its four self-rated checks, the seconds used, the
  /// scenario frame, the story used and a note (see interview.dart). Only
  /// rows with a detail are drill attempts.
  TextColumn get detail => text().withDefault(const Constant(''))();
}

/// An interview story for the story bank: written once in four parts and
/// shown as STAR (Situation, Task, Action, Result) or CAR (Context, Action,
/// Result, where Context is the situation and task together). A row with a
/// [ref] holds only the links for one of Udyoga's story cards, whose text
/// stays on the card and is read from there.
@DataClassName('StoryRow')
class LearnStories extends Table with SyncedRow {
  TextColumn get title => text()();
  TextColumn get situation => text().withDefault(const Constant(''))();
  TextColumn get task => text().withDefault(const Constant(''))();
  TextColumn get action => text().withDefault(const Constant(''))();
  TextColumn get result => text().withDefault(const Constant(''))();

  /// Comma-separated row ids of the criteria ([LearnCriteria]) it shows.
  TextColumn get criteria => text().withDefault(const Constant(''))();

  /// Comma-separated row ids of the interview drills ([LearnItems]) it
  /// answers.
  TextColumn get drills => text().withDefault(const Constant(''))();

  /// The Udyoga story card it links (`udyoga.story.<id>`), '' for the
  /// learner's own story.
  TextColumn get ref => text().withDefault(const Constant(''))();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// A spoken practice round with the interviewer (J3): the drills asked,
/// the text of each answer and, when an AI scored it, both scoring runs.
/// Only text is kept: the round's recordings stay in a temporary folder on
/// the device and are deleted when the round screen closes.
@DataClassName('RoundRow')
class LearnRounds extends Table with SyncedRow {
  TextColumn get programId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get day => text()();

  /// A framework id from the interview engine (`nhs_values`, `private` …).
  TextColumn get framework => text().withDefault(const Constant('private'))();

  /// The panel, level and silence settings it ran with, as JSON.
  TextColumn get settings => text().withDefault(const Constant(''))();

  /// The questions, as JSON: each drill's question, its item id and the
  /// criterion row ids it tests.
  TextColumn get questions => text()();

  /// The saved text of each answer by question number, follow-ups
  /// included and labelled, as JSON.
  TextColumn get answers => text().withDefault(const Constant('{}'))();

  /// The AI's two scoring runs and the engine version that checked them,
  /// as JSON; '' when it was not scored by an AI.
  TextColumn get scoring => text().withDefault(const Constant(''))();

  /// When the round finished (an ISO time), null while it runs.
  TextColumn get finished => text().nullable()();
}

/// A job journey (plan format 3): one per program. [journey] is the plan's
/// `journey` as last sent (the job's data and any stages of its own); the
/// app fills in the rest from the dated templates when it shows it, so a
/// template update reaches every journey. [stage] and [progress] are the
/// learner's and stay when the plan comes again.
@DataClassName('JourneyRow')
class LearnJourneys extends Table with SyncedRow {
  TextColumn get programId => text()();

  /// The journey as sent, as JSON.
  TextColumn get journey => text()();

  /// The stage the learner is on (a `journeyStages` id), '' before they
  /// pick one.
  TextColumn get stage => text().withDefault(const Constant(''))();

  /// What the learner did, as JSON: per stage, the artefacts ticked or
  /// noted, the checklist items ticked, the last check result and a pasted
  /// draft (see journey_book.dart).
  TextColumn get progress => text().withDefault(const Constant('{}'))();
  TextColumn get updated => text()();
}

/// A source the job dossier read (journey plan J5): text the learner
/// pasted (board papers, a staff survey page, reviews they read), the
/// advert Udyoga sent, or a record an official reader fetched (NHS ODS,
/// CQC, Companies House). A fact card is verified only when its quote is
/// in [body]. Kept so a card can be checked again.
@DataClassName('FactSource')
class LearnFactSources extends Table with SyncedRow {
  TextColumn get programId => text()();
  TextColumn get employer => text().withDefault(const Constant(''))();

  /// One of `sourceKinds` in dossier.dart.
  TextColumn get kind => text()();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get title => text().withDefault(const Constant(''))();

  /// The source's own date (yyyy-MM-dd): a board meeting, a survey year's
  /// publication, a report; '' when not known.
  TextColumn get sourceDate => text().withDefault(const Constant(''))();

  /// When it was pasted or fetched (an ISO time).
  TextColumn get fetchedAt => text()();

  /// The text itself, clipped (see `maxSourceText`).
  TextColumn get body => text()();
}

/// A fact card in a job's dossier: a claim, the exact sentence that
/// supports it and where that sentence is from. [status] is `verified`
/// (the quote was found in the source's text), `user-confirmed` (the
/// learner checked it themselves) or `inference` (not checked: always
/// labelled so).
@DataClassName('FactCard')
class LearnFacts extends Table with SyncedRow {
  TextColumn get programId => text()();
  TextColumn get employer => text().withDefault(const Constant(''))();
  TextColumn get claim => text()();

  /// The [LearnFactSources] row the quote was checked against, '' when none.
  TextColumn get sourceId => text().withDefault(const Constant(''))();
  TextColumn get sourceUrl => text().withDefault(const Constant(''))();
  TextColumn get sourceTitle => text().withDefault(const Constant(''))();

  /// The source's own date (yyyy-MM-dd), '' when not known.
  TextColumn get sourceDate => text().withDefault(const Constant(''))();

  /// When the source was read (an ISO time), '' when it never was.
  TextColumn get fetchedAt => text().withDefault(const Constant(''))();

  /// The exact supporting sentence, '' when there is none yet.
  TextColumn get quote => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('inference'))();

  /// One of `factKinds` in dossier.dart.
  TextColumn get kind => text().withDefault(const Constant('other'))();

  /// yyyy-MM-dd from which the card is flagged as maybe out of date, set
  /// by its kind's source cycle (see `staleAfterFor`).
  TextColumn get staleAfter => text().withDefault(const Constant(''))();

  /// Who proposed it: `you`, `ai`, `udyoga` or `reader`.
  TextColumn get origin => text().withDefault(const Constant('you'))();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// A skill and how far it has come against where it should be.
@DataClassName('Skill')
class LearnSkills extends Table with SyncedRow {
  TextColumn get name => text()();
  TextColumn get category => text().withDefault(const Constant('General'))();

  /// 0 (none) to 5 (expert).
  IntColumn get level => integer().withDefault(const Constant(0))();
  IntColumn get target => integer().withDefault(const Constant(3))();
  TextColumn get updated => text()();
}

/// Evidence for the candidate's portfolio.
@DataClassName('PortfolioItem')
class LearnPortfolio extends Table with SyncedRow {
  TextColumn get title => text()();

  /// project | certificate | publication | talk | contribution | degree
  TextColumn get kind => text().withDefault(const Constant('project'))();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get day => text()();

  /// Comma-separated skill names it shows.
  TextColumn get skills => text().withDefault(const Constant(''))();
  TextColumn get summary => text().withDefault(const Constant(''))();
}

/// Knowledge notes.
@DataClassName('Note')
class LearnNotes extends Table with SyncedRow {
  TextColumn get title => text()();
  TextColumn get body => text().withDefault(const Constant(''))();

  /// Comma-separated.
  TextColumn get tags => text().withDefault(const Constant(''))();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// A flashcard, reviewed on a spaced-repetition schedule (see review.dart).
@DataClassName('Flashcard')
class LearnCards extends Table with SyncedRow {
  TextColumn get front => text()();
  TextColumn get back => text()();
  TextColumn get deck => text().withDefault(const Constant('General'))();
  TextColumn get courseId => text().nullable()();

  /// Optional media, each a web address or a file path on this device. A
  /// cloze card hides `{{c1::answer}}` spans in [front] instead of using [back].
  TextColumn get image => text().withDefault(const Constant(''))();
  TextColumn get audio => text().withDefault(const Constant(''))();

  /// The day it is next shown.
  TextColumn get due => text()();

  /// Days between the last review and [due]; 0 while new or relearning.
  IntColumn get interval => integer().withDefault(const Constant(0))();
  RealColumn get ease => real().withDefault(const Constant(2.5))();

  /// Recalls in a row since it was last forgotten.
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  TextColumn get created => text()();

  /// The sending app's stable id for a card that came in a study plan
  /// (for example `udyoga.story.<id>`), '' otherwise. When the plan comes
  /// again, the card with the same ref is updated in place and keeps its
  /// schedule and reviews.
  TextColumn get ref => text().withDefault(const Constant(''))();

  /// The plan a [ref] card came from (its title in lower case), '' for the
  /// user's own cards.
  TextColumn get plan => text().withDefault(const Constant(''))();

  /// The day the card's plan came again without it (the story was deleted
  /// in the sending app), '' while it is in use. A retired card is kept
  /// with its reviews but no longer shown for review.
  TextColumn get retired => text().withDefault(const Constant(''))();
}

/// One review of a flashcard.
@DataClassName('CardReview')
class LearnReviews extends Table with SyncedRow {
  TextColumn get cardId => text()();
  TextColumn get day => text()();

  /// 0 again, 1 hard, 2 good, 3 easy.
  IntColumn get grade => integer()();
}

/// An achievement earned; the row id is the achievement's key.
@DataClassName('Unlock')
class LearnUnlocks extends Table with SyncedRow {
  TextColumn get day => text()();
}

/// Shared with Udyoga (see brahma_core's bridges.dart): Udyoga writes the
/// study plan, Vidya writes what was finished.
@DataClassName('StudyPlan')
class BridgeStudyPlans extends Table with SyncedRow, StudyPlanColumns {}

@DataClassName('StudyProgressRow')
class BridgeStudyProgress extends Table with SyncedRow, StudyProgressColumns {}

/// Sachiva's work log (one row, `sachiva.worklog`): Sachiva writes it,
/// Vidya only reads it for "From your work" suggestions (work_log.dart).
@DataClassName('WorkLogRow')
class BridgeWorkLog extends Table with SyncedRow, WorkLogColumns {}

@DataClassName('Pref')
class Prefs extends Table with SyncedRow, PrefColumns {}

@DataClassName('OutboxItem')
class Outbox extends Table with OutboxColumns {}

@DataClassName('SyncCursor')
class SyncCursors extends Table with SyncCursorColumns {}

@DataClassName('LocalSetting')
class LocalSettings extends Table with LocalSettingColumns {}
