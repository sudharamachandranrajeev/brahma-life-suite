import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart';

// Table names are unique across the Brahma suite: every app on an account
// reads the same change log and applies only its own tables. Udyoga's all
// start with `job_` or `career_`.
//
// Dates are yyyy-MM-dd, times local yyyy-MM-ddTHH:mm. JSON columns hold what
// the AI returned (see domain/advisor.dart) and are read through the domain
// models, never shown raw.

/// An opening, from a job feed, the AI search or typed in.
@DataClassName('Job')
class JobListings extends Table with SyncedRow {
  TextColumn get title => text()();
  TextColumn get company => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();

  /// ISO 3166 alpha-2, upper case ('GB', 'IE', 'IN'); '' when unknown.
  TextColumn get country => text().withDefault(const Constant(''))();
  BoolColumn get remote => boolean().withDefault(const Constant(false))();

  /// Yearly figures in [currency] when the advert gives them.
  IntColumn get salaryMin => integer().nullable()();
  IntColumn get salaryMax => integer().nullable()();
  TextColumn get currency => text().withDefault(const Constant(''))();

  /// The advert's own wording ("£24,000 - £26,500 a year", "Band 4").
  TextColumn get salaryText => text().withDefault(const Constant(''))();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get posted => text().nullable()();
  TextColumn get closing => text().nullable()();

  /// adzuna | reed | arbeitnow | remotive | jobicy | ai | manual; with the
  /// source's own id, so a refresh updates instead of duplicating.
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get sourceId => text().withDefault(const Constant(''))();
  TextColumn get found => text()();

  /// new | saved | dismissed | applied
  TextColumn get status => text().withDefault(const Constant('new'))();

  /// 0 to 100: the AI's when it has assessed the job, else the local match.
  IntColumn get fit => integer().nullable()();

  /// Who set [fit]: local (the offline match, redone whenever the profile
  /// changes) | triage (the AI's quick score) | ai (a full assessment).
  TextColumn get fitBy => text().withDefault(const Constant('local'))();

  /// The AI's assessment (FitAssessment), '' until asked.
  TextColumn get assessment => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// The search plans that found it, as a JSON list of plan ids ('' for
  /// none yet). See domain/search_plans.dart.
  TextColumn get plans => text().withDefault(const Constant(''))();

  /// The day the advert was judged closed (yyyy-MM-dd); null while live.
  /// An expired job moves to the archive and is never deleted for it.
  TextColumn get expired => text().nullable()();

  /// Why it expired: closed | dropped | gone | age | duplicate | manual
  /// (domain/expiry.dart).
  TextColumn get expiredWhy => text().withDefault(const Constant(''))();

  /// The days the job page was opened, as a JSON list ('' for never).
  TextColumn get viewed => text().withDefault(const Constant(''))();

  /// The day the person brought it back from the archive; a closing date or
  /// age limit does not archive it again after that.
  TextColumn get restored => text().nullable()();
}

/// An application and where it stands.
@DataClassName('JobApplication')
class JobApplications extends Table with SyncedRow {
  TextColumn get jobId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get company => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get url => text().withDefault(const Constant(''))();

  /// See domain/pipeline.dart.
  TextColumn get stage => text().withDefault(const Constant('preparing'))();
  TextColumn get applied => text().nullable()();

  /// When to chase it up, and what to ask.
  TextColumn get followUp => text().nullable()();
  TextColumn get followUpNote => text().withDefault(const Constant(''))();

  /// The CV sent (career_resumes id).
  TextColumn get resumeId => text().nullable()();
  TextColumn get reference => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Last change of stage, for "no reply in N days".
  TextColumn get updated => text()();
}

/// What happened on an application: sent, chased, heard back, interviews.
@DataClassName('JobEvent')
class JobEvents extends Table with SyncedRow {
  TextColumn get applicationId => text()();
  TextColumn get at => text()();

  /// applied | followup | reply | interview | offer | rejected | withdrawn | note
  TextColumn get kind => text()();
  TextColumn get summary => text().withDefault(const Constant(''))();
}

/// One pre-employment check or step between an offer and the first day.
@DataClassName('JobCheck')
class JobChecks extends Table with SyncedRow {
  TextColumn get applicationId => text()();

  /// identity | references | criminal_record | health | qualifications |
  /// forms | contract | notice | start | other
  TextColumn get kind => text()();
  TextColumn get title => text()();

  /// todo | sent | done | not_needed
  TextColumn get status => text().withDefault(const Constant('todo'))();
  TextColumn get due => text().nullable()();
  TextColumn get done => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
}

/// A copy kept by the candidate: the advert as it read, or the application
/// as sent. Job sites delete both after a while.
@DataClassName('Archived')
class JobArchive extends Table with SyncedRow {
  TextColumn get applicationId => text().nullable()();
  TextColumn get jobId => text().nullable()();

  /// advert | application
  TextColumn get kind => text()();
  TextColumn get at => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get content => text()();
}

/// Recruiters, hiring managers, referrers and other leads.
@DataClassName('Lead')
class CareerContacts extends Table with SyncedRow {
  TextColumn get name => text()();

  /// recruiter | hiring_manager | referral | peer | mentor | referee | other
  TextColumn get kind => text().withDefault(const Constant('recruiter'))();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get company => text().withDefault(const Constant(''))();
  TextColumn get email => text().withDefault(const Constant(''))();
  TextColumn get phone => text().withDefault(const Constant(''))();
  TextColumn get linkedin => text().withDefault(const Constant(''))();

  /// Where the lead was found (a team page, a job advert...).
  TextColumn get source => text().withDefault(const Constant(''))();

  /// new | contacted | replied | cold. Since schema 4 these three follow the
  /// person's newest conversation (domain/conversations.dart); they are kept
  /// so the Contacts and Today pages read them as before.
  TextColumn get status => text().withDefault(const Constant('new'))();
  TextColumn get lastContact => text().nullable()();
  TextColumn get followUp => text().nullable()();
  TextColumn get jobId => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  // Where the person was found and why the user may contact them (UK GDPR:
  // the source and the lawful basis are recorded for every contact).

  /// The page the person was found on (an advert, a team page...).
  TextColumn get sourceUrl => text().withDefault(const Constant(''))();

  /// advert | team_page | speaker | register | met | archive | inbound |
  /// referral | other
  TextColumn get sourceKind => text().withDefault(const Constant('other'))();

  /// When they were found, yyyy-MM-dd.
  TextColumn get foundOn => text().nullable()();

  /// legitimate_interest | they_contacted | consent
  TextColumn get basis => text().withDefault(const Constant('legitimate_interest'))();
  TextColumn get basisNote => text().withDefault(const Constant(''))();

  /// True when the person asked not to be contacted: the composer is
  /// blocked and lead imports skip their address and profile.
  BoolColumn get doNotContact => boolean().withDefault(const Constant(false))();

  /// "Keep in touch every N weeks", or null for no reminder.
  IntColumn get keepInTouchWeeks => integer().nullable()();
}

/// One of a person's identities on a channel: an e-mail address, a LinkedIn
/// profile, a phone number. One person can have many.
@DataClassName('ContactHandle')
class ContactHandles extends Table with SyncedRow {
  @override
  String get tableName => 'career_handles';

  TextColumn get contactId => text()();

  /// email | linkedin | bluesky | phone | in_person | other
  TextColumn get channel => text()();

  /// The address, profile URL, Bluesky handle or number.
  TextColumn get handle => text()();

  /// Which of the user's own accounts talks to it ('' for any).
  TextColumn get account => text().withDefault(const Constant(''))();

  /// The one to use first on this channel. ("primary" is an SQL keyword.)
  BoolColumn get primary => boolean().named('is_primary').withDefault(const Constant(false))();
}

/// One thread with one person on one channel.
@DataClassName('Conversation')
class Conversations extends Table with SyncedRow {
  @override
  String get tableName => 'career_conversations';

  /// The person (career_contacts id); null while the sender is unknown and
  /// the thread waits in the Screener.
  TextColumn get contactId => text().nullable()();

  /// email | linkedin | bluesky | phone | in_person | other
  TextColumn get channel => text()();

  /// The user's own account on that channel ('' when there is one only).
  TextColumn get account => text().withDefault(const Constant(''))();

  /// api (sent and received by Udyoga) | manual (logged by the user) |
  /// import (from an export file) | helper (from a helper app on this
  /// computer, through the career hand-off folder: docs/handoff.md)
  TextColumn get mode => text().withDefault(const Constant('manual'))();

  /// The channel's own thread id (a Gmail thread, a Bluesky convo), so a
  /// later fetch or import adds to this thread.
  TextColumn get externalId => text().nullable()();

  /// Who the other side is as the channel gave it (an address or profile
  /// URL); names the sender of a Screener thread.
  TextColumn get peer => text().withDefault(const Constant(''))();
  TextColumn get subject => text().withDefault(const Constant(''))();

  /// draft | to_send | awaiting_reply | replied | follow_up | closed
  TextColumn get status => text().withDefault(const Constant('draft'))();
  TextColumn get followUp => text().nullable()();
  TextColumn get jobId => text().nullable()();

  /// Time of the newest message, for sorting.
  TextColumn get lastAt => text()();
  IntColumn get unread => integer().withDefault(const Constant(0))();

  /// The scam check a helper app ran on the thread, as JSON
  /// {"level": "caution" | "high", "signs": [...]}; '' when none was run or
  /// nothing was found. Since schema 14.
  TextColumn get scam => text().withDefault(const Constant(''))();

  /// Why a helper app picked the thread as career-related, as a JSON list
  /// of short reasons; '' for threads from anywhere else. Since schema 14.
  TextColumn get reasons => text().withDefault(const Constant(''))();
}

/// One message in a conversation, or the user's note on it.
@DataClassName('ThreadMessage')
class Messages extends Table with SyncedRow {
  @override
  String get tableName => 'career_messages';

  TextColumn get conversationId => text()();

  /// out | in | note
  TextColumn get direction => text()();

  /// Plain text.
  TextColumn get body => text().withDefault(const Constant(''))();

  /// When it was sent; for a logged message, when the user says it was.
  TextColumn get sentAt => text()();

  /// api | manual | import | ai_draft | helper
  TextColumn get source => text().withDefault(const Constant('manual'))();

  /// logged | invite (a LinkedIn connection note, logged) | draft | queued |
  /// sent | failed | received; through a helper app also sending | waiting |
  /// cancelled (docs/handoff.md)
  TextColumn get status => text().withDefault(const Constant('logged'))();

  /// The provider's message id (Message-ID...), so nothing is stored twice.
  TextColumn get externalId => text().nullable()();
  TextColumn get inReplyTo => text().nullable()();

  /// The AI draft this message came from.
  TextColumn get draftOf => text().nullable()();
}

/// A post in the weekly plan: when to post it, the draft, and whether it
/// went out. The user posts by hand (or presses Post for Bluesky); nothing
/// is posted on its own.
@DataClassName('PlannedPost')
class CareerPosts extends Table with SyncedRow {
  @override
  String get tableName => 'career_posts';

  /// linkedin | bluesky
  TextColumn get channel => text().withDefault(const Constant('linkedin'))();

  /// The slot, local time (YYYY-MM-DDTHH:mm).
  TextColumn get at => text()();

  /// What it is about, before there is a draft.
  TextColumn get topic => text().withDefault(const Constant(''))();
  TextColumn get body => text().withDefault(const Constant(''))();

  /// The draft after the humanizer, when the user ran it.
  TextColumn get humanized => text().withDefault(const Constant(''))();

  /// planned | posted | skipped ("due" is a planned post whose time has
  /// come).
  TextColumn get status => text().withDefault(const Constant('planned'))();

  /// The post's address, pasted by the user or given by Bluesky.
  TextColumn get postUrl => text().withDefault(const Constant(''))();
  TextColumn get postedAt => text().nullable()();
}

/// CVs: the base one made from the profile and those tailored to a job.
@DataClassName('Resume')
class CareerResumes extends Table with SyncedRow {
  TextColumn get name => text()();
  TextColumn get jobId => text().nullable()();
  TextColumn get created => text()();

  /// ResumeDoc as JSON.
  TextColumn get content => text()();

  /// What was changed for the job, keyword cover and cautions (TailorNotes).
  TextColumn get tailoring => text().withDefault(const Constant(''))();
}

/// AI reports: profile assessment, career map, market scans. Kept so they can
/// be compared over time; the newest of each kind is the current one.
@DataClassName('Report')
class CareerReports extends Table with SyncedRow {
  /// assessment | career_map
  TextColumn get kind => text()();
  TextColumn get created => text()();
  TextColumn get content => text()();

  /// Web pages the AI read for it, as JSON [{title, url}].
  TextColumn get sources => text().withDefault(const Constant('[]'))();
}

/// Self-improvement: certifications, courses, degrees, skills and goals.
@DataClassName('GrowthItem')
class CareerGrowth extends Table with SyncedRow {
  TextColumn get title => text()();

  /// certification | course | degree | skill | experience | goal
  TextColumn get kind => text()();
  TextColumn get provider => text().withDefault(const Constant(''))();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get why => text().withDefault(const Constant(''))();
  TextColumn get cost => text().withDefault(const Constant(''))();
  TextColumn get duration => text().withDefault(const Constant(''))();

  /// suggested | planned | doing | done | dropped
  TextColumn get status => text().withDefault(const Constant('suggested'))();

  /// 0 to 100.
  IntColumn get progress => integer().withDefault(const Constant(0))();
  TextColumn get target => text().nullable()();
  TextColumn get done => text().nullable()();

  /// The career path it serves, by name, when it came from the map.
  TextColumn get path => text().withDefault(const Constant(''))();
  TextColumn get added => text()();
}

/// A route track: one way into a country being worked on, with dated
/// milestones and the trigger that starts or switches it. Several run side
/// by side (say Ireland now, the UK if a sponsor appears).
@DataClassName('RouteTrack')
class CareerTracks extends Table with SyncedRow {
  /// ISO alpha-2.
  TextColumn get country => text()();

  /// The route's id from the route tables ("gb.skilled-worker"), or ''.
  TextColumn get routeId => text().withDefault(const Constant(''))();
  TextColumn get title => text()();

  /// active | paused | done | dropped
  TextColumn get status => text().withDefault(const Constant('active'))();

  /// What starts or switches this track ("a sponsored offer at £41,700").
  TextColumn get trigger => text().withDefault(const Constant(''))();

  /// JSON list of {id, title, due (yyyy-MM-dd or null), done (yyyy-MM-dd or null), todo (row id or null)}.
  TextColumn get milestones => text().withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get added => text()();
}

/// An interview practice round.
@DataClassName('PracticeSession')
class CareerPractice extends Table with SyncedRow {
  TextColumn get jobId => text().nullable()();
  TextColumn get role => text()();

  /// standard | competency | technical | toughest | ai
  TextColumn get mode => text()();
  TextColumn get started => text()();

  /// The question set (PracticeQuestion list as JSON).
  TextColumn get questions => text()();

  /// Mean of the scored answers, 0 to 10.
  RealColumn get score => real().nullable()();

  /// The role profile (career_role_profiles) the round's questions came
  /// from, if any.
  TextColumn get profileId => text().nullable()();

  /// The panel scoring of the round (interview plan I3) as JSON: the
  /// framework and each answer's scores with the quotes they rest on, ''
  /// until scored. Text only, like the transcripts.
  TextColumn get debrief => text().withDefault(const Constant(''))();

  /// How nervous the candidate felt before and after the round, 1 (calm)
  /// to 5 (very nervous), when they said (interview plan I4).
  IntColumn get nervesBefore => integer().nullable()();
  IntColumn get nervesAfter => integer().nullable()();
}

/// A role to practise for (interview plan I3): the criteria from its advert
/// and person specification, and the framework its panel scores with.
@DataClassName('RoleProfileRow')
class CareerRoleProfiles extends Table with SyncedRow {
  TextColumn get title => text()();
  TextColumn get employer => text().withDefault(const Constant(''))();
  TextColumn get jobId => text().nullable()();

  /// A framework id (domain/interview_scoring.dart).
  TextColumn get framework => text().withDefault(const Constant('private'))();

  /// Criterion list as JSON.
  TextColumn get criteria => text().withDefault(const Constant('[]'))();

  /// ai | manual
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get added => text()();
  TextColumn get updated => text()();
}

/// A whole interview process being rehearsed (interview plan I2): its
/// stages as edited, and how far it has got, so it can be picked up later.
@DataClassName('ProcessRow')
class CareerProcesses extends Table with SyncedRow {
  TextColumn get name => text()();

  /// The template it started from.
  TextColumn get template => text().withDefault(const Constant(''))();
  TextColumn get profileId => text().nullable()();

  /// InterviewProcess as JSON.
  TextColumn get process => text()();

  /// ProcessProgress as JSON: each stage's round, what it covered and what
  /// it carries forward. Text only.
  TextColumn get progress => text().withDefault(const Constant('{}'))();
  TextColumn get started => text()();
  TextColumn get updated => text()();
}

/// One answer in a practice round and its evaluation.
@DataClassName('PracticeAnswer')
class CareerAnswers extends Table with SyncedRow {
  TextColumn get sessionId => text()();
  IntColumn get question => integer()();
  TextColumn get answer => text()();
  TextColumn get at => text()();

  /// AnswerReview as JSON, '' until evaluated.
  TextColumn get review => text().withDefault(const Constant(''))();
  RealColumn get score => real().nullable()();
}

/// A document of the candidate's that Udyoga has read: a CV, a reference,
/// interview notes, an advert. The file stays where it is on the device;
/// what was read from it syncs, so every device builds the same profile.
/// The id comes from the content hash, so the same file found on two
/// devices is one row.
@DataClassName('CareerDocument')
class CareerDocuments extends Table with SyncedRow {
  /// SHA-256 of the file's bytes, hex.
  TextColumn get hash => text()();
  TextColumn get name => text()();

  /// cv | reference | interview | advert | application | certificate |
  /// notes | other (see domain/companion.dart).
  TextColumn get kind => text().withDefault(const Constant('other'))();
  TextColumn get summary => text().withDefault(const Constant(''))();

  /// DocumentReading.facts as JSON.
  TextColumn get facts => text().withDefault(const Constant('[]'))();

  /// The text read from the file (Word, text, Markdown); '' for PDFs,
  /// which the AI reads whole.
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get found => text()();

  /// When the AI read it; null until then.
  TextColumn get analysed => text().nullable()();

  /// False when the candidate asked Udyoga to ignore it.
  BoolColumn get use => boolean().withDefault(const Constant(true))();
}

/// A question to the candidate about their own profile: two documents
/// disagree, a claim needs a figure, a point is unconfirmed.
@DataClassName('ProfileQuestion')
class CareerQuestions extends Table with SyncedRow {
  /// What it is about, e.g. "Start date at Acme".
  TextColumn get topic => text()();
  TextColumn get question => text()();

  /// Why it is asked: the conflicting statements and where they are.
  TextColumn get why => text().withDefault(const Constant(''))();

  /// Likely answers to pick from, JSON list of strings.
  TextColumn get choices => text().withDefault(const Constant('[]'))();

  /// open | answered | dismissed
  TextColumn get status => text().withDefault(const Constant('open'))();
  TextColumn get answer => text().withDefault(const Constant(''))();
  TextColumn get asked => text()();
  TextColumn get answered => text().nullable()();

  /// True once the answer has been written into the profile.
  BoolColumn get applied => boolean().withDefault(const Constant(false))();
}

/// One day's check-in: the question asked, the candidate's answer and what
/// Udyoga took from it.
@DataClassName('CheckIn')
class CareerJournal extends Table with SyncedRow {
  /// yyyy-MM-dd.
  TextColumn get day => text()();
  TextColumn get prompt => text()();
  TextColumn get entry => text().withDefault(const Constant(''))();

  /// CheckInDigest as JSON, '' until read.
  TextColumn get digest => text().withDefault(const Constant(''))();
  TextColumn get at => text()();
}

/// A story from the candidate's own work, in STAR form, that proves one or
/// more competencies; the raw material for applications and interviews.
@DataClassName('Story')
class CareerStories extends Table with SyncedRow {
  TextColumn get title => text()();
  TextColumn get situation => text().withDefault(const Constant(''))();
  TextColumn get task => text().withDefault(const Constant(''))();
  TextColumn get action => text().withDefault(const Constant(''))();
  TextColumn get result => text().withDefault(const Constant(''))();

  /// Competency ids (domain/companion.dart), JSON list.
  TextColumn get competencies => text().withDefault(const Constant('[]'))();

  /// checkin | document | practice | manual | sachiva
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get sourceId => text().nullable()();

  /// For a story imported from another app (Sachiva), what the import wrote,
  /// as JSON: `sha` (of the story as imported, so a later import can tell
  /// whether the candidate changed it), `gone` (no longer in the other
  /// app) and `questions` (what the draft still needs). '' otherwise.
  TextColumn get imported => text().withDefault(const Constant(''))();

  /// The role criteria a practice answer evidenced, JSON list of text.
  TextColumn get criteria => text().withDefault(const Constant('[]'))();

  /// False until the candidate has checked it is true as written.
  BoolColumn get confirmed => boolean().withDefault(const Constant(false))();
  TextColumn get added => text()();

  /// Framework standards and person-specification criteria the story
  /// evidences, JSON list of {"framework": id, "item": id}
  /// (domain/evidence.dart). One story can carry many. Added in schema 14.
  TextColumn get tags => text().withDefault(const Constant('[]'))();

  /// When it happened, yyyy-MM-dd (or yyyy-MM); null when not given, and
  /// then [added] stands in. Added in schema 14.
  TextColumn get happened => text().nullable()();
}

/// Where a story was used: a supporting statement, an application or an
/// interview answer, so the same story is not given twice to one employer.
@DataClassName('StoryUse')
class CareerStoryUses extends Table with SyncedRow {
  TextColumn get storyId => text()();

  /// statement | application | interview
  TextColumn get kind => text()();

  /// The role profile, application or round it went into; '' if none.
  TextColumn get refId => text().withDefault(const Constant(''))();
  TextColumn get employer => text().withDefault(const Constant(''))();
  TextColumn get role => text().withDefault(const Constant(''))();

  /// The criterion it answered, in the person specification's words.
  TextColumn get criterion => text().withDefault(const Constant(''))();
  TextColumn get at => text()();
}

/// Shared with Vidya (see brahma_core's bridges.dart): Udyoga writes the
/// study plan, Vidya writes what was finished.
@DataClassName('StudyPlan')
class BridgeStudyPlans extends Table with SyncedRow, StudyPlanColumns {}

@DataClassName('StudyProgressRow')
class BridgeStudyProgress extends Table with SyncedRow, StudyProgressColumns {}

/// Shared by Sachiva (see brahma_core's bridges.dart): its work log, one row
/// ([WorkLog.rowId]). Sachiva writes it; Udyoga only reads it.
@DataClassName('WorkLogRow')
class BridgeWorkLog extends Table with SyncedRow, WorkLogColumns {}

/// The app-relevant files of the candidate's career file folder, as the
/// device that reads the folder last saw them, so devices without the
/// folder apply the same settings, recipes and Vidya plans. Only an
/// allow-list travels (see domain/career_file_sync.dart), inside the
/// end-to-end-encrypted sync like every other row. The id is the path.
@DataClassName('CareerFileDoc')
class CareerFileDocs extends Table with SyncedRow {
  /// Relative to the career folder, with forward slashes:
  /// `settings/udyoga.json`, `settings/vidya-….json`, `recipes/….json`.
  TextColumn get path => text()();

  /// settings | vidya-plan | recipe
  TextColumn get kind => text()();

  /// SHA-256 of [content] as UTF-8, hex.
  TextColumn get sha256 => text()();

  /// The file's text; '' once removed from the folder (the row is then
  /// tombstoned).
  TextColumn get content => text().withDefault(const Constant(''))();

  /// When this version was read (UTC, ISO 8601).
  TextColumn get updated => text()();

  /// The device that read it: its name, for "from device …".
  TextColumn get device => text().withDefault(const Constant(''))();
}

/// A saved role search (role search plan U3): the role, the family titles
/// shown with which are switched on, NOT words, employers to leave out and
/// places. The routine refresh runs every saved search; the Jobs page shows
/// how many jobs on the list are new since the person last looked.
@DataClassName('SavedSearchRow')
class CareerSavedSearches extends Table with SyncedRow {
  /// What the person calls it; the role until renamed.
  TextColumn get name => text()();

  /// The role as typed.
  TextColumn get role => text()();

  /// Family titles as JSON: each FamilyTitle plus "on" (switched on).
  TextColumn get titles => text().withDefault(const Constant('[]'))();

  /// Search the typed title only (family expansion off).
  BoolColumn get exactOnly => boolean().withDefault(const Constant(false))();

  /// Tasks and tools searched as well, JSON list of text.
  TextColumn get skills => text().withDefault(const Constant('[]'))();

  /// Words that rule a job out, JSON list of text.
  TextColumn get notWords => text().withDefault(const Constant('[]'))();

  /// Employers and agencies left out, JSON list of text.
  TextColumn get notEmployers => text().withDefault(const Constant('[]'))();

  /// HomeArea list as JSON; empty: the profile's home areas.
  TextColumn get places => text().withDefault(const Constant('[]'))();

  /// profile (made from a profile keyword or target role, untouched since)
  /// | user (saved or edited by the person).
  TextColumn get origin => text().withDefault(const Constant('user'))();
  TextColumn get created => text()();
  TextColumn get updated => text()();

  /// When the person last opened it; null: never.
  TextColumn get lastLooked => text().nullable()();

  /// Ids of the listed jobs it matched when last looked at, JSON list, so
  /// the rest count as new.
  TextColumn get seen => text().withDefault(const Constant('[]'))();

  /// Only jobs a new entrant could be sponsored for: pay at the new-entrant
  /// floor or more, in a code still open (schema 18).
  BoolColumn get newEntrant => boolean().withDefault(const Constant(false))();
}

/// A role insight ("Approach this role", role search plan U4): one row per
/// role, its id taken from the role's title, so asking again on any device
/// replaces the same row instead of adding a second.
@DataClassName('RoleInsightRow')
class CareerRoleInsights extends Table with SyncedRow {
  /// The role as typed.
  TextColumn get role => text()();

  /// The whole insight as JSON (lib/domain/role_insight.dart): every
  /// section with its source and date, AI-written parts marked.
  TextColumn get content => text()();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// A care location registered with CQC, from CQC's monthly "HSCA Active
/// Locations" file (Open Government Licence). Kept on this device only and
/// never synced: any device can download the public file again. The
/// registered manager and nominated individual columns of the file are
/// personal data and are never stored.
@DataClassName('CqcLocation')
class CqcLocations extends Table {
  TextColumn get locationId => text()();
  TextColumn get providerId => text()();
  TextColumn get providerName => text()();
  TextColumn get locationName => text()();
  TextColumn get town => text().withDefault(const Constant(''))();
  TextColumn get postcode => text().withDefault(const Constant(''))();
  TextColumn get localAuthority => text().withDefault(const Constant(''))();
  TextColumn get providerLocalAuthority => text().withDefault(const Constant(''))();

  /// The regulated activities marked Y, "|"-joined, without the "Regulated
  /// activity - " prefix ("Personal care|Nursing care"), plus "Care home
  /// with nursing" for a nursing home (cqcNursingHome).
  TextColumn get activities => text().withDefault(const Constant(''))();

  /// The latest overall rating ("Good"), or '' when not yet rated.
  TextColumn get rating => text().withDefault(const Constant(''))();
  BoolColumn get dormant => boolean().withDefault(const Constant(false))();
  BoolColumn get careHome => boolean().withDefault(const Constant(false))();
  TextColumn get companiesHouse => text().withDefault(const Constant(''))();

  /// The location's public website and phone (schema 18). Never a person's
  /// name: the registered manager and nominated individual are not read.
  TextColumn get website => text().withDefault(const Constant(''))();
  TextColumn get phone => text().withDefault(const Constant(''))();

  /// Where the location is, when the file gives it (schema 18).
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();

  /// The names reduced for matching (domain/cqc.dart cqcKey).
  TextColumn get providerKey => text()();
  TextColumn get locationKey => text()();

  @override
  Set<Column> get primaryKey => {locationId};
}

@DataClassName('Pref')
class Prefs extends Table with SyncedRow, PrefColumns {}

@DataClassName('OutboxItem')
class Outbox extends Table with OutboxColumns {}

@DataClassName('SyncCursor')
class SyncCursors extends Table with SyncCursorColumns {}

@DataClassName('LocalSetting')
class LocalSettings extends Table with LocalSettingColumns {}

/// A switch into a sponsored care job from inside the UK (sponsorship plan
/// S3): the care job the person works in for three months before that
/// employer can issue a certificate of sponsorship. The dates and checks
/// are worked out from these facts and the shipped rules, never stored.
@DataClassName('SwitchPathRow')
class CareerSwitchPaths extends Table with SyncedRow {
  TextColumn get employer => text()();
  TextColumn get jobTitle => text().withDefault(const Constant(''))();

  /// The occupation code the employer would sponsor: 6135 or 6136.
  TextColumn get soc => text().withDefault(const Constant('6135'))();

  /// The day the job started (yyyy-MM-dd); null while it is only planned.
  TextColumn get started => text().nullable()();

  /// Hours a week the contract guarantees.
  RealColumn get weeklyHours => real().nullable()();

  /// Pounds an hour, before tax.
  RealColumn get hourlyRate => real().nullable()();

  /// guaranteed | zero (zero-hours) | bank | '' (not known yet).
  TextColumn get contract => text().withDefault(const Constant(''))();

  /// Checklist items done, as JSON {item id: yyyy-MM-dd}.
  TextColumn get checklist => text().withDefault(const Constant('{}'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// Postcodes looked up on postcodes.io (sponsorship plan S4), kept so each
/// is asked once. Device only, not synced. A postcode the service did not
/// know is kept with no position, so it is not asked again.
@DataClassName('PostcodePoint')
class PostcodePoints extends Table {
  /// Upper case, one space before the last three characters.
  TextColumn get postcode => text()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();

  /// The local authority ("admin_district"), or ''.
  TextColumn get district => text().withDefault(const Constant(''))();

  /// The local authority's code ("codes.admin_district"); null for a row
  /// asked before schema 19.
  TextColumn get districtCode => text().nullable()();

  /// The census small area for the area profile (schema 19): the 2021 MSOA
  /// in England and Wales, the 2022 data zone in Scotland, the Super Data
  /// Zone in Northern Ireland. '' when postcodes.io gives none; null for a
  /// row asked before schema 19, which is asked again when the card needs it.
  TextColumn get censusArea => text().nullable()();

  /// When it was asked (yyyy-MM-dd).
  TextColumn get fetched => text()();

  @override
  Set<Column> get primaryKey => {postcode};
}

/// What the person has learned about an employer's stance on sponsoring a
/// switch (sponsorship plan S4): shown on every advert from that employer.
@DataClassName('EmployerStanceRow')
class CareerEmployerStances extends Table with SyncedRow {
  TextColumn get employer => text()();

  /// The name reduced for matching (domain/sponsors.dart sponsorKey).
  TextColumn get employerKey => text()();

  /// supports | refuses | unknown
  TextColumn get stance => text().withDefault(const Constant('unknown'))();

  /// The day it was learned (yyyy-MM-dd).
  TextColumn get day => text()();

  /// Where it came from ("email from HR", a link).
  TextColumn get source => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// A care job advert seen on social media (sponsorship plan S5), kept with
/// its check as evidence. Only the advert itself is kept: no poster's
/// profile, no commenters, no other people's messages.
@DataClassName('SocialLeadRow')
class CareerSocialLeads extends Table with SyncedRow {
  /// facebook | instagram | tiktok | telegram | whatsapp | linkedin | other
  TextColumn get platform => text().withDefault(const Constant('other'))();
  TextColumn get url => text().withDefault(const Constant(''))();

  /// The advert's text as shown or read from the screenshot.
  TextColumn get advertText => text().withDefault(const Constant(''))();

  /// The screenshot's file name in the app's evidence folder, on the device
  /// that saved it; '' when there is none.
  TextColumn get imageFile => text().withDefault(const Constant(''))();

  /// A hash of the normalised text, so a reposted advert is one lead.
  TextColumn get textHash => text().withDefault(const Constant(''))();
  TextColumn get employer => text().withDefault(const Constant(''))();

  /// The verdict band's id (domain/social_advert.dart) when last checked.
  TextColumn get verdict => text().withDefault(const Constant(''))();

  /// The check's signals as JSON, with the day it ran.
  TextColumn get evidence => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// new | checking | contacted | applied | dismissed | reported
  TextColumn get status => text().withDefault(const Constant('new'))();
  TextColumn get created => text()();
  TextColumn get updated => text()();
}

/// One step in the job search, for the activity log and case-study journal
/// (plan A2): a search, a page opened, a stage change, a follow-up, a
/// practice round, a call. The person can rate how a finished step went.
@DataClassName('ActivityStep')
class CareerActivity extends Table with SyncedRow {
  @override
  String get tableName => 'career_activity';

  /// Local time, yyyy-MM-ddTHH:mm:ss.
  TextColumn get at => text()();

  /// The application (job_applications id) it was part of, if any.
  TextColumn get applicationId => text().nullable()();

  /// An ActivityKind name (domain/activity.dart): search | openPage | fill |
  /// submitSeen | mailMatched | followUp | practice | feedback | callLogged |
  /// updateCheck | sectionStep | profileInterview | jobMarked | other.
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get detail => text().withDefault(const Constant(''))();
  TextColumn get url => text().nullable()();

  /// How it went, 1 (badly) to 5 (very well), when the person said.
  IntColumn get feedbackRating => integer().nullable()();
  TextColumn get feedbackNote => text().withDefault(const Constant(''))();

  /// The step this one follows from: a matched confirmation e-mail points
  /// to the confirmation page seen for the same application (schema 27).
  TextColumn get linkedId => text().nullable()();
}

/// A problem Udyoga ran into (a mail check, a page or site that could not be
/// read), queued for the developer. Technical facts only: never names,
/// addresses, links with their queries, job titles or employers (see
/// domain/activity.dart, reportProblem). Synced, so the queue can be read
/// from any device.
@DataClassName('ProblemReport')
class CareerProblemReports extends Table with SyncedRow {
  @override
  String get tableName => 'career_problem_reports';

  /// UTC, ISO 8601: the last time it happened that day.
  TextColumn get at => text()();

  /// mail | siteWatch | pageReader | browser | other
  TextColumn get kind => text()();
  TextColumn get what => text()();
  TextColumn get error => text().withDefault(const Constant(''))();
  TextColumn get version => text().withDefault(const Constant(''))();
  TextColumn get platform => text().withDefault(const Constant(''))();

  /// How many times that day.
  IntColumn get times => integer().withDefault(const Constant(1))();
}

/// A question an application form asked (plan A3, question inventory): the
/// exact words, where it was seen and its limit. Similar questions share a
/// group, and the group has one master answer.
@DataClassName('FormQuestion')
class CareerFormQuestions extends Table with SyncedRow {
  @override
  String get tableName => 'career_form_questions';

  /// The question exactly as the form put it.
  TextColumn get question => text()();

  /// Lower case, punctuation and filler words taken out, for grouping
  /// (domain/question_inventory.dart, normaliseQuestion).
  TextColumn get normalised => text()();

  /// The portal's host name, e.g. jobs.example.com.
  TextColumn get host => text().withDefault(const Constant(''))();
  TextColumn get employer => text().withDefault(const Constant(''))();
  TextColumn get jobId => text().nullable()();
  TextColumn get applicationId => text().nullable()();

  /// The form's limit, when it gives one.
  IntColumn get wordLimit => integer().nullable()();
  IntColumn get charLimit => integer().nullable()();

  /// Local time it was first seen, yyyy-MM-ddTHH:mm:ss.
  TextColumn get firstSeen => text()();

  /// The group of similar questions: the id of the question that started it.
  TextColumn get groupId => text()();
}

/// One wording of an answer to a group of similar questions: short, medium
/// or full. Suggested until the person approves it; the master answer of a
/// group is the approved wordings marked master (one per length).
@DataClassName('FormAnswer')
class CareerFormAnswers extends Table with SyncedRow {
  @override
  String get tableName => 'career_form_answers';

  TextColumn get groupId => text()();

  /// short | medium | full
  TextColumn get length => text()();
  TextColumn get body => text()();

  /// suggested | approved
  TextColumn get status => text().withDefault(const Constant('suggested'))();
  BoolColumn get master => boolean().withDefault(const Constant(false))();

  /// Where the draft came from: you | ai | guide
  TextColumn get origin => text().withDefault(const Constant('you'))();
  TextColumn get created => text()();
  TextColumn get changed => text()();
}

/// Which application used which answer wording, so the outcome (shortlisted
/// or not, read from the application's stage) can be told per wording.
@DataClassName('AnswerUse')
class CareerAnswerUses extends Table with SyncedRow {
  @override
  String get tableName => 'career_answer_uses';

  TextColumn get answerId => text()();
  TextColumn get questionId => text()();
  TextColumn get applicationId => text().nullable()();
  TextColumn get at => text()();
}

/// What a page said about an employer (plan A3, employer brief), or what the
/// person had on screen in research mode (plan A4): one short item with its
/// source link and date. Only from pages the person opened, or the
/// employer's own pages Udyoga fetched when asked.
@DataClassName('EmployerNote')
class CareerEmployerNotes extends Table with SyncedRow {
  @override
  String get tableName => 'career_employer_notes';

  /// The employer as named; '' when the page did not make it clear.
  TextColumn get employer => text().withDefault(const Constant(''))();

  /// The employer's name in lower case letters and digits only, for lookup.
  TextColumn get employerKey => text().withDefault(const Constant(''))();

  /// value | word | hiring | tests | interview | tip | benefit | role |
  /// staff | candidate | redFlag | fact | capture (see NoteKind)
  TextColumn get kind => text()();
  TextColumn get body => text()();
  TextColumn get sourceUrl => text()();
  TextColumn get sourceTitle => text().withDefault(const Constant(''))();

  /// The date the source gives, yyyy-MM-dd; '' when it gives none.
  TextColumn get sourceDate => text().withDefault(const Constant(''))();

  /// Local time Udyoga read it, yyyy-MM-ddTHH:mm:ss.
  TextColumn get seen => text()();
  TextColumn get jobId => text().nullable()();
  TextColumn get applicationId => text().nullable()();

  /// A hash of the kind, employer and text, so the same item is kept once.
  TextColumn get hash => text()();
}

/// A custom section (plan A5): a list of things to do or keep for an
/// application, such as pre-employment checks or assessment centre tasks,
/// or one standing alone. A row marked [template] is a saved template, not
/// a section in use.
@DataClassName('SectionRow')
class CareerSections extends Table with SyncedRow {
  @override
  String get tableName => 'career_sections';

  TextColumn get title => text()();

  /// The application (job_applications id) it belongs to; null: standalone.
  TextColumn get applicationId => text().nullable()();

  /// True for a saved template; [templateName] is what the list calls it.
  BoolColumn get template => boolean().withDefault(const Constant(false))();
  TextColumn get templateName => text().withDefault(const Constant(''))();

  /// Where it came from: you | page (proposed from a page) | ai | template
  TextColumn get origin => text().withDefault(const Constant('you'))();

  /// The page it was proposed from, if any (web addresses only).
  TextColumn get sourceUrl => text().nullable()();

  /// Local time, yyyy-MM-ddTHH:mm:ss.
  TextColumn get created => text()();
  TextColumn get changed => text()();
}

/// One item of a custom section: a note, a date, a choice, a file kept on
/// the device, or a checklist. Each may have a due date and be done.
@DataClassName('SectionItemRow')
class CareerSectionItems extends Table with SyncedRow {
  @override
  String get tableName => 'career_section_items';

  TextColumn get sectionId => text()();
  IntColumn get position => integer().withDefault(const Constant(0))();

  /// text | date | choice | file | checklist (domain/sections.dart).
  TextColumn get kind => text()();
  TextColumn get title => text()();

  /// What it is for, in plain words, when known (templates, proposals).
  TextColumn get help => text().withDefault(const Constant(''))();

  /// The value: the text, the date (yyyy-MM-dd), the chosen option, or for
  /// a file its name and SHA-256 as JSON (the file stays on the device).
  TextColumn get value => text().withDefault(const Constant(''))();

  /// A choice's options, JSON list of text.
  TextColumn get options => text().withDefault(const Constant('[]'))();

  /// A checklist's sub-items, JSON list of {"title", "done"}.
  TextColumn get checklist => text().withDefault(const Constant('[]'))();

  /// yyyy-MM-dd, or null for no due date.
  TextColumn get due => text().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// Drafted by Udyoga or the AI and not yet confirmed by the person.
  BoolColumn get suggested => boolean().withDefault(const Constant(false))();
  TextColumn get changed => text()();
}

/// One answer to a profile interview question (profile interview plan,
/// Release 1): which layer and topic it belongs to, the question from the
/// built-in library (assets/interview/questions.json) and, for a question
/// asked once per job, the job it is about. Holds the person's own words,
/// the follow-ups they answered and the three wordings Udyoga offered.
@DataClassName('InterviewAnswerRow')
class CareerInterviewAnswers extends Table with SyncedRow {
  @override
  String get tableName => 'career_interview_answers';

  /// past | current (future comes in a later release).
  TextColumn get layer => text()();

  /// The library topic, e.g. "duties", "wins", "week"; "confirm" for a
  /// question merged in from the old Confirm your profile list.
  TextColumn get topic => text()();

  /// The library question id; for a merged old question, its row id.
  TextColumn get questionId => text()();

  /// What the question is about: a job key for a per-job question, a month
  /// (yyyy-MM) for the monthly prompt, '' for a question asked once.
  TextColumn get subject => text().withDefault(const Constant(''))();

  /// The subject as shown ("Ward Clerk, Sample Trust").
  TextColumn get subjectLabel => text().withDefault(const Constant(''))();
  TextColumn get answer => text().withDefault(const Constant(''))();

  /// The follow-ups asked and answered, JSON list of {"ask", "answer"}.
  TextColumn get followUps => text().withDefault(const Constant('[]'))();

  /// said | estimated | suggested (domain/profile_interview.dart).
  TextColumn get tag => text().withDefault(const Constant('said'))();

  /// Where a picked or pre-filled answer came from: you | cv | document |
  /// worklog | question | ai.
  TextColumn get source => text().withDefault(const Constant('you'))();

  /// What the answer rests on, e.g. `question:ID`, `doc:ID`,
  /// `worklog:2026-12`; '' for the person's own words.
  TextColumn get sourceLink => text().withDefault(const Constant(''))();

  /// The three wordings, JSON {"plain", "corporate", "cv", "origin"}.
  TextColumn get wordings => text().withDefault(const Constant('{}'))();

  /// plain | corporate | cv | '' when none was kept.
  TextColumn get chosen => text().withDefault(const Constant(''))();

  /// answered | later | skipped
  TextColumn get status => text().withDefault(const Constant('answered'))();

  /// Local time, yyyy-MM-ddTHH:mm:ss.
  TextColumn get created => text()();
  TextColumn get changed => text()();
}

/// One line of evidence kept from a profile interview answer: the wording
/// the person chose, how sure it is (said, estimated or suggested) and the
/// answer it rests on. A suggested line reaches no CV or form until the
/// person confirms it.
@DataClassName('EvidenceLineRow')
class CareerEvidenceLines extends Table with SyncedRow {
  @override
  String get tableName => 'career_evidence_lines';

  /// The career_interview_answers row it came from.
  TextColumn get answerId => text()();
  TextColumn get body => text()();

  /// plain | corporate | cv
  TextColumn get version => text().withDefault(const Constant('plain'))();

  /// said | estimated | suggested
  TextColumn get tag => text().withDefault(const Constant('said'))();

  /// led | did | supported | fact: how much of it was the person's own.
  TextColumn get strength => text().withDefault(const Constant('did'))();

  /// What the line rests on, as on its answer.
  TextColumn get sourceLink => text().withDefault(const Constant(''))();

  /// False until the person confirms a suggested line is true as written.
  BoolColumn get confirmed => boolean().withDefault(const Constant(true))();

  /// Where it was used: '' or "profile" once added to the profile.
  TextColumn get used => text().withDefault(const Constant(''))();
  TextColumn get created => text()();
  TextColumn get changed => text()();
}

/// Why the person did not apply for a job (plan B2): "Didn't apply", "Not
/// for me" or "Gave up on the form", with the reasons they picked, as
/// stable codes (domain/skip_reasons.dart), and an optional note. The person
/// can edit or delete each one. One "Didn't apply" or "Not for me" row per
/// job (id `skip.<job id>`), so two devices marking the same job write one
/// row; a "Gave up on the form" row per time it happened.
@DataClassName('SkipRow')
class CareerSkipReasons extends Table with SyncedRow {
  @override
  String get tableName => 'career_skip_reasons';

  /// The job_listings id; '' for an application with no job.
  TextColumn get jobId => text().withDefault(const Constant(''))();

  /// The job_applications id, for "Gave up on the form".
  TextColumn get applicationId => text().nullable()();

  /// didnt_apply | not_for_me | gave_up
  TextColumn get kind => text()();

  /// The reason codes, as a JSON list ('[]' for none given).
  TextColumn get reasons => text().withDefault(const Constant('[]'))();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// "Will apply later": the day to be reminded (yyyy-MM-dd) and the to-do
  /// (career_growth id) made for it.
  TextColumn get laterOn => text().nullable()();
  TextColumn get todoId => text().nullable()();

  /// Local time, yyyy-MM-ddTHH:mm:ss.
  TextColumn get created => text()();
  TextColumn get changed => text()();
}
