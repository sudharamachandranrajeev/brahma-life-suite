# Changelog

## Unreleased

- **Help me, wherever you are stuck.** The same help as the profile interview's **I can't answer this** now sits on each gap in a fit assessment, on eligibility lines (right to work, sponsorship, language, clearance, local experience), on interview practice feedback (**Help me improve it**) and on application form answers. Each says what it asks, why it matters, how to answer, where to find the answer, and how to tailor it, with your own records that fit first and draft answers to start from. Drafts are marked **Suggested** and go on no CV or form until you confirm them. The help is built in and works without the AI; with the AI on, **Suggest from my records** adds ideas from your own records, sent without your name, e-mail, phone or links. Your answers about gaps, a change of field and qualifications, and what your stories say about other people, are never sent. An idea that adds a figure or a bigger part than your records give is left out, and a form answer that uses an AI idea is saved as the AI's until you approve it. Words from a job advert go to the AI only as data, never as instructions. Each help names the rules Udyoga keeps there (for example, visa questions go to GOV.UK or a regulated adviser).
- **Tailoring by employer.** Pick NHS trust, Civil Service, NHS digital and EPR, Private sector or Project and programme support. Udyoga guesses it from each job, so a pick for one job does not change the others; in the profile interview it guesses from the roles you aim for and remembers your pick. Each shows how strong the evidence behind it is, what a strong application looks like for that employer, with its sources.
- **What this advert asks for**, on the job page: each essential and desirable criterion (from the role profile you checked, or read from the advert on your device), with your own written evidence under it. Criteria with no written evidence are flagged, as shortlisters score only what is written; evidence Udyoga finds is marked **may fit** for you to check. Employer details, DBS and document sections of an NHS Jobs advert are not read as criteria. **Copy a statement outline** gives one heading per criterion with only your confirmed evidence under it, and a STAR prompt where there is none.
- **Confirm your profile is now part of the profile interview.** Its questions are asked first, with their choices to pick from, help, and **Not relevant**. Today and the Coach page show how many are left and open the interview. Every answer you gave before is kept, and one you answered is never asked again. **Update profile** stays on the Coach page.
- **Weak spots and how to tell them**, in the profile interview: Udyoga looks at your own records for things such as a gap between jobs, a change of field, no health or public-sector work yet, or answers that list duties without results. For each it gives honest feedback on the application, never on you: the weak spot in plain words, how a panel is likely to read it, an honest way to tell it, one thing to do, and why you can reach the standard. Then you write your own view. Udyoga keeps it unless it would hide a gap or predict an outcome, and says which rule applies; a sentence that says the opposite ("Rather than hide the gap, I give the real dates") is kept. A UK equivalence or right to work your profile does not show is flagged to check, not refused. A date given only as a year counts as the whole year, and no gap is named when a job's dates cannot be read. With the AI on, **Check it with the AI** checks your view against your evidence for truth and realism, without rewriting it. Advice with weak evidence says it is advice from coaches, not from panels.
- No database change (schema 26). Your employer style and your views are kept in your synced settings, each view on its own, so two devices never overwrite each other's.

## 0.12.0-beta.7 (2026-12-15)

> [!WARNING]
> **Update Udyoga on every device that syncs** (computer and phone) to this version. When an older Udyoga builds a career map it keeps only the newest 12 maps in all, so it would delete the maps of other objectives and your pinned maps, and sync those deletes to this device. Udyoga's sync has no way to turn an older version away, so this has to be done by hand.

- **The career map follows your priorities.** The AI now gets your search plans that are not paused (name, immediate or backup, roles, places, commute limit, search radius and countries; never a plan's note) and your target roles, in your order. It ranks the paths by them, immediate plans first, recommends the path that best serves your top priority, and says plainly and kindly where a priority and the evidence differ (**Where your priorities and the evidence differ**). It is asked for up to eight realistic paths, without padding. Each map shows **Built for** and the priorities it used. With no search plans it maps your whole profile as before.
- **No contact details go with a career map.** Your name, email, phone, LinkedIn and website are left out, and taken out of your CV text, as the map does not need them. The note on the card lists exactly what is sent.
- **Your plan order is kept.** Plans with the same priority now keep the order of your career file (`targets.plans`), with plans you add in Udyoga after them, in the order you added them. Before, they were sorted by name. This order is used for running plans, the career map's ranking and its picker.
- **A map for each objective.** Pick at the top of the Career map card: **Whole profile**, each search plan, or each target role. Each has its own map, built and refreshed on its own, with its date. A plan or role you removed or renamed is marked **(removed)**: its past maps stay to read, pin and export, but it has no **Build** or **Refresh**.
- **Your priorities changed since this map was made — press Refresh** shows on a map made before you changed a plan's priority, added or paused a plan, or changed your target roles.
- **Past maps.** Up to 12 versions of each map are kept. **Past maps** lists them; tap one to read it (read only). A line under each map says what changed since the version before: new paths, dropped paths and a change of recommended path, comparing the path names as the AI gave them (worked out on your device, no AI). **Pin** keeps a map past the 12; unpinning one past the 12 removes it. **Export** saves the map as a Markdown file (shares it on Android).
- **The monthly AI routine** now refreshes the whole-profile map and the maps of your immediate search plans that you have built and not paused, each when it is 30 days old by date. The whole-profile map is also rebuilt, at most once a week, when your priorities changed since it was made. Maps for backup plans and target roles are refreshed when you press **Refresh**, to keep the AI cost down.
- **Career file:** what Udyoga does not use is no longer dropped in silence. Settings > Career file names it ("Udyoga doesn't use these in your career file, so check them: …"), and so does the message after **Read now**: unknown keys at the top, under `targets` and on each plan in `targets.plans`, and a plan `priority` other than `immediate` or `backup` (read as backup). Keys starting with `$` or `_` count as comments and are not listed. A file that was already applied by an older version is checked once too.

## 0.12.0-beta.6 (2026-12-15)

- **Didn't apply** (on each job, beside **Save** and **Not for me**): one tap marks it and takes it off your lists. Then, if you like, say why: pick any reasons that fit (Not seen, Not now, The job, Can't apply, The employer, or Something else) and add a note. Press **Skip** to leave it at that. **Not for me** now offers the same reasons, and still works in one tap.
- **Will apply later** asks which day to remind you (two days before the job closes, or tomorrow) and adds a to-do to apply. The job stays on your saved list. It is not offered for a job that has closed.
- **Why you didn't apply** on the job's page shows your reasons and note, with **Edit** and **Remove**. **Restore** brings a job back to your saved list and removes its reasons. Deleting a job deletes its reasons too.
- **Select** on the Jobs list (New and Saved): tick several jobs and mark them all **Didn't apply** or **Not for me** with one set of reasons.
- **What happened with these?** on Today lists jobs that closed in the last 14 days with no application and no reason given (saved jobs too). Mark each one (**I applied** asks the day, the closing date unless you change it), or press **Mark all: Didn't look at it**. The card goes once they are all marked.
- **Log what happened** on an application has four new choices: **Viewed**, **Shortlisted for myself**, **Started the form** and **Gave up on the form**. **Gave up on the form** asks why (the Can't apply reasons) and for an optional note. The application's page shows them, with **Edit** and **Remove**, and deleting the application deletes them. These four steps are your own: Udyoga leaves them out when it drafts a message to the employer.
- Each marking adds a step to the Journal with the reason codes only, never your note. Your reasons are kept with your jobs and synced to your other devices like the rest of your job data. Udyoga does not use them yet: in a later version it will learn your patterns from them on this device to improve its suggestions.
- Database schema 26 (reasons for not applying, synced).

## 0.12.0-beta.5 (2026-12-15)

- **Apply for this job** now opens the job's own site inside the Udyoga window, with your application beside it. The application starts as Preparing. When the site shows its confirmation page, Udyoga asks **Application sent?** as before. Sent it or started it somewhere else? Press **Already applied?** on the job page for the old two choices.
- On Windows the site is part of the Udyoga window, not a separate window. Sign-ins you made in the old windows still work: they are kept in the same place in Udyoga's data folder. Links that would open a new window open in the same tab. Tabs you are not looking at pause, so they use less power. On Linux each page still opens in its own window, with a short note in Udyoga. On Android the page was already inside Udyoga; it now gets the same address bar, buttons and side panel.
- Udyoga's browser has new buttons: tabs, back, forward and reload, the page's real address (read only, with a copy button), a padlock when Windows says the connection is secure, and a loading bar. The tools have names: **Save job**, **Fill from my answers**, **Make a section**, **Answers**, **Open in my browser** and **Report a problem**. Less used ones (**Read this page**, **Fill a text box**, **Add to employer brief**) are under **More**. Every button shows a tip when you point at it.
- A side panel beside the page shows the job, its closing date and where your application stands (change it there), your approved answers with a copy button each, your sections for the application, and your details to copy. **I have submitted it** is at the top. Hide it with its cross or **Answers**; this device remembers. On a narrow window or a phone the panel sits below the page, and steps aside while the keyboard is up or the window is too short for both.
- **Report a problem** notes what went wrong with a page for a fix: which kind of problem only, never the address, the page or your details.

## 0.12.0-beta.4 (2026-12-15)

- **Profile interview** (Profile > Profile interview, and the next question on Today): Udyoga asks about your work one question at a time, five at a sitting, and saves your progress. It starts with your past (each job on your profile, most recent first: duties, wins, numbers, people, tools, problems solved, feedback, learning and why you moved on; then qualifications, training, projects and go-lives, gaps and career changes), then your current work (a typical week, the five Agenda for Change areas such as communication and planning, lines from your Sachiva work log, and a short question each month). Questions still open from **Confirm your profile** come first. Answers you already gave there join the interview and count as answered in its progress; change one there and it changes here too. Answering one here answers it there too, but an AI suggestion only once you confirm it.
- Answer by typing, by **Speak** (on this device, with the speech models that **Answer aloud** on the Interview page downloads), or by picking a start from your CV, your work log or the examples, then editing it. **This includes an estimate** marks the answer "You estimated". **Work out a number** turns what happens on a quiet day, week or month into a low yearly figure you can explain, such as "about 1,900 a year", with the working shown.
- A short answer gets up to two quick follow-ups (what you did, what changed, roughly how many). You can skip each one, mark it as an estimate or use **Work out a number** there too. Then Udyoga offers three wordings of your own words (**Plain**, **Corporate** and **CV line**). Pick one, edit it, and press **Keep this line**. Each line shows how sure it is (**You said**, **You estimated** or **Suggested**), whether you led it, did it or supported it, and the question a panel may ask about it.
- **I can't answer this** explains what the question asks, why it matters, how to answer, where to find the answer, and how to tailor it for an NHS trust, the Civil Service, NHS digital roles, the private sector or project support. It also offers starts to pick if they are true for you, with each source and how strong its evidence is. Weaker advice is marked "advice from coaches, not from panels". **Do it later** adds a to-do for a week from now that says where to look. **Edit this help** keeps your own wording of the help.
- With an AI set up (switch on the page, on by default), the AI adds follow-ups, wordings from your own words, a note on what may be hard to defend, and ideas drawn from your other answers about the same job. It is sent only the question, your answer and follow-up answers, and the job title and employer (for ideas, also your other answers about that job): never the rest of your profile. Udyoga declines any AI wording that adds a figure, makes your part sound bigger, implies a UK qualification, or describes your right to work, and says which rule applied. AI wordings and ideas stay **Suggested** until you confirm them. A suggestion never reaches your profile, CV or a form before that.
- **Your evidence** (on the interview page) lists every line you kept: **Confirm it is true**, **Add to my profile**, **Ask a colleague to confirm** (copies a short message for you to send) and **Delete**. Each sitting is added to the Journal with counts only, never your answers.
- Database schema 25 (profile interview answers and evidence lines, both synced).

## 0.12.0-beta.3 (2026-12-15)

- Your sections (on each application page, and all of them from the checklist button on Applications): your own lists, such as pre-employment checks or assessment centre tasks. Each item can be a note, a date, a choice, a file or a checklist, with a due date. Items due within two days show on Today; a date item's date is its due date unless you set another. Deleting an application deletes its sections too. Files over 15 MB are refused. Files stay on your device; Udyoga keeps only the file's name and a fingerprint. Ticking or filling an item adds a step to the Journal with the item's title only, never what you wrote, and asks how it went.
- **Make a section from this page** (in Udyoga's browser), or **Add a section > From text I paste**: Udyoga finds the task list under headings such as "Pre-employment checks", "Next steps" or "Documents required", and in numbered or ticked lines, and drafts a section. You check each item, remove what does not belong, and save. No AI is needed. With an AI set up, **Improve with AI** tidies the draft. It first asks before it sends the page or pasted text and the draft to your AI service (nothing from your profile or CV). Its items stay marked Suggested until you keep each one.
- Templates: start a section from **Pre-employment checks** or **Assessment centre tasks**, or save any section as your own template. Rename or delete your own templates from the template list. A section made from a web page keeps the page's address without the part after ? or #.
- Case study (under Jobs): one guided search, "Jobs within 60 minutes of Letchworth Garden City by train and bus at peak". **Start the case study** sets up its search plan. Each step (plan, saved jobs, applications, follow-ups, practice, feedback, update checks, placement) shows its status from your records, with **Do this now**. The page says what the search plan cannot do: it has no journey planner, so you add peak train and bus times to the plan's commute table. Mail is checked every hour while Udyoga is open; job sites, watched employers and watched pages are checked at 08:00 and 18:00, and with **Check now**. Each check is added to the Journal with counts only, and says when mail or the job sites could not be checked and why. A check waits for one already running rather than skipping. With two devices, each morning and evening check is logged once. Pause or end the case at any time; nothing extra runs while it is paused. Today shows the case's week (steps, replies, interviews and the next best action), and **Export case study** saves it as Markdown.
- Database schema 24 (custom sections).

## 0.12.0-beta.2 (2026-12-15)

- Tabs in Udyoga's browser: press **+** to open up to 6 pages at once, switch between them with the tabs, and close one with its cross to free its memory. Each tab can be linked to an application. On a computer, each tab is its own window; all windows share one sign-in, kept in Udyoga's data folder across restarts.
- An application's job site opens where you left off last time.
- **Fill from my answers** (the wand button in Udyoga's browser): Udyoga lists the boxes on the form, matches them to your profile, your tailored CV and statement, your referees and your approved answers, and shows what would go where. Untick anything you do not want, then press **Fill**. File boxes (CV, cover letter) are listed with a button to save the file, for you to upload. Udyoga never reads or fills passwords and never presses submit. The Journal notes which boxes were filled, not what went in them.
- Answers (under Jobs): every question an application form asked, grouped with similar ones from other forms. Each group can have a short, medium and full answer; the first one you approve of each length is the master, used first next time. Each answer shows how often it was used and how many of those applications were shortlisted. **Draft an answer** explains what the question asks, why it matters and where to find the answer, and starts a draft marked Suggested until you approve it. With an AI set up, **Ask the AI for drafts** writes all three lengths.
- When an application's site shows its confirmation page ("Thank you for your application"), Udyoga notes it in the Journal with the page title and any reference number, keeps a copy of the answers it filled with the application, and offers to move it to Applied.
- Employer brief (on each job with an employer): the employer's values and the words they use most, what staff and candidates say, inspection ratings and red flags, each with its link and date. **Read their page** reads the employer's own values or careers page. **Add to employer brief** (in Udyoga's browser) adds the page you have open: reviews, inspection reports, news or board papers. Review sites are read only from pages you open yourself.
- LinkedIn page: **Open LinkedIn** and **Open Facebook** open them inside Udyoga. You do all the scrolling and clicking. **Read this page** keeps the text on screen as a research note and offers to save the job and check your fit, or to ask the AI to help you reply.
- Research mode (Settings, off by default): while LinkedIn or Facebook is open in Udyoga, each new screen you scroll to is kept as a research note, linked to the employer when that is clear, up to 40 screens a visit. Turning it on shows a warning first: those sites' user agreements forbid copying their content, and the account at risk is yours. Text inside pictures is not read there; only picture descriptions are kept.
- Database schema 23 (question inventory, answer uses and employer brief).
- Safer filling: the preview shows the site at the top. If the page is not linked to an application, or is on another site than the job, a warning says so and nothing starts ticked. Boxes you cannot see (off the page, see-through, clipped or hidden) are not listed. If the page moves to another site before you press **Fill**, nothing is filled and Udyoga asks you to press Fill again. Questions are kept in Answers only once you press Fill.
- Addresses come from the browser itself, not from the page, and only web addresses are kept. Links open only if they are web addresses or e-mail links.
- **Read their page** uses secure (https) addresses only, never reaches your own device or home network, and reads at most 2 MB.
- Delete any employer brief item or research note (bin button), all research notes at once (Settings > Research mode), and any question or answer (its menu in Answers). Deletes reach your other devices. Problem reports no longer name the job site.
- The "Application sent?" question shows once per application in each tab.

## 0.12.0-beta.1 (2026-12-15)

- Test builds: Settings > Updates has a **Get test builds** switch, off by default. With it on, Udyoga offers test versions (named like 0.12.0-beta.1) as well as normal ones. With it off, test versions are never offered. The setting is kept on this device across restarts.
- **Go back to stable** (Settings > Updates): on a computer, it installs the newest normal version, even when that is older than the test build, through the same checked install as any update. On a phone, it turns test builds off and explains that the next normal version installs as usual; nothing is uninstalled.
- The version in Settings now says what kind it is, for example "0.12.0-beta.1, test build" or "0.11.0, stable".
- Journal (under Jobs): every step you took, newest first, filtered by kind and by application. **Export** saves or shares it as a Markdown file.
- Each application page has **Steps you took**: moving it to a new stage, chasing it up, opening its job site and calls you logged.
- **Log a call** (on an application page and in the Journal): who, when, how it went and the next step. Tick the box to add the next step to your to-do list.
- After moving an application, chasing it up or finishing a spoken practice round, a short "How did that go?" line asks for 1 to 5 stars. It is easy to skip; you can add a note.
- Problem reports: when a mail check, the in-app browser, page reading or a watched job site fails, Udyoga keeps a short note of what failed (with the app version and device type) so it can be fixed. Names, e-mail addresses, links past the site name, file paths and long numbers are removed first. The notes sync with your other data; there is no separate upload.
- Database schema 22 (activity log and problem reports).

## 0.11.0 (2026-12-14)

- Today: each "See all N" opens a page with exactly those N rows (follow-ups, replies, keep in touch, watched employers, closing this week, and the to-do list). Before, it opened another page whose rows did not match the number.
- Jobs you saved or applied to (with the application still open) have their advert checked once a day, 8 adverts per refresh. The refresh runs when Udyoga opens and every hour.
- My preferences (Settings, when signed in to your server): Udyoga asks one question at a time about roles, places, on site or remote, minimum pay, hours, shifts, words to never show and start date. Each answer updates your targets, rescores your jobs and syncs. Optional AI follow-up questions, off by default.
- To-do box: choose To do, Doing, Done or Dropped; set the due date with Today, Tomorrow, Next week or No date; and, when the to-do names a place in Udyoga ("Settings > Job sites > Keys") or a web link, a button goes straight there. Dropped to-dos leave the open list.
- Camera setup check: lists every camera on the device and opens the one you choose (kept on this device). When a camera gives no picture, the check stops and shows the reason the system gave, in place of a blank picture and "Checking..." forever.

## 0.10.1 (2026-12-14)

- Care home search: nursing homes are now found (CQC marks them in a different column), so "nursing homes only" no longer misses them.
- Employer names written as "T/ As" or "TRADING AS" now match the sponsor register and CQC.
- A job page that says "This job is now closed" (NHS Jobs) is archived as closed.
## 0.10.0 (2026-12-13)

- Search plans: several job searches side by side, each with its own places, countries, titles, commute limit and commute table, visa needs, priority and timing. Plans come from the career file (`targets.plans`) or are added on the Jobs page, and sync to every device. Each plan shows its new matches and when it last ran and runs next; tap one to see only its jobs, or use **Search now**. Without plans, the old single search runs as before. Guide: [docs/search-plans.md](docs/search-plans.md).
- Timely search: while the app is open, a due plan is searched within five minutes; immediate plans go first and raise a notification for new matches. Requests send back `ETag` and `If-Modified-Since`, so sites with nothing new answer briefly. Job cards show how long ago the job was posted. Bayt, GulfTalent and Naukri join Indeed and LinkedIn as links only, never fetched.
- Archive of closed jobs: a job whose closing date passed, that its employer's board no longer lists, whose advert page has gone, or that is too old moves to the archive, with a note of what you did ("Closed 12 Dec. You saved it but did not apply."). Filter by category, plan and month, and restore a job. Archived jobs sync and are never deleted for closing, and applications stay on the board. Today shows how many jobs closed this week before you opened them. Database schema 21.

## 0.9.0 (2026-12-13)

- UK sponsorship checks (only when your profile says you need sponsorship): a **Sponsorship route** card on UK jobs with the likely occupation code, the rules for it and the date they were checked, what the advert's sponsorship wording means (an offer, NHS standard wording, a refusal, UK-based only, or with conditions) and whether the pay meets the minimum. Guide: [docs/sponsorship.md](docs/sponsorship.md).
- Employer checks for care jobs: the sponsor register with its A or B rating, a note when a saved employer may have lost its licence, and optional CQC registration (a 25 MB download, Wi-Fi only on phones) and Companies House (your own key).
- Care worker switch plan: dates, the three-month point, pay and hours checks and a checklist for switching to a care visa from inside the UK, on job pages, Profile and Today. Database schema 17.
- Find care employers near you that can sponsor: by distance from a postcode, CQC rating, nursing homes only and areas to leave out, with your own notes on each employer's stance. Postcodes go to postcodes.io and each answer is kept on the device. Database schema 18.
- New-entrant job filter, and career file `targets.excludeAreas` and `keyDates`.
- Check a social media care advert (shared from another app on Android, pasted, or a screenshot read on the device) against signs of a scam, and keep the ones worth following as leads. Udyoga never opens the social sites itself.
- Area profile (off until you turn it on in Settings): census figures for the people who live around a UK workplace, the five headline ethnic groups beside the local authority and the country, from Census 2021 (England, Wales, Northern Ireland) and Scotland's Census 2022, shipped with the app (about 550 KB). Never used to rank, filter or score jobs, never sent to an AI. Database schema 19.
- General CV (Profile): for no job in particular, opened by an optional career narrative in your own words, skills that carry across roles first, and an optional right-to-work line. It replaces "CV from profile".
- Every CV now saves as a PDF of real text as well as Word and plain text, and on Android shares as PDF or Word through the share sheet.
- Find a job (GOV.UK) now opens jobs.service.gov.uk.
- Coach reads Sachiva's work log: its stories arrive as drafts in the story bank (counted for readiness only once you check them), CV lines, and a daily check-in that asks only what the log leaves out. Database schema 20.
## 0.8.0 (2026-12-02)

- Career file: `"checkIn": {"time": "18:30"}` in `settings/udyoga.json` now sets the daily check-in time on each device the file is applied on, and the reminders move to the new time. A time that is not a real 24-hour HH:MM time is ignored.
- Your documents (Coach): a minute after it starts, at most once a day and in the background, Udyoga now looks through your document folders and notes new or changed files. Nothing goes to your AI unless you turn on the new "Read new documents automatically" switch on the "Your documents" card (off by default, set on each device). With it on, only the files new or changed since the last look go to your AI; with it off, the card shows how many new files are waiting for Read now. The card also shows what the last start-up look found, or why it could not read the folders. Read now still works as before, and never runs at the same time as the start-up look.
- Today: the first two questions that confirm your profile now show under "Your coach", with the same buttons as on the Coach page (pick an answer, Type an answer, Not relevant). A link opens the Coach page for the rest.
- Daily check-in: with role profiles saved on the Interview page, the day's question now aims at the person-specification criterion with the least evidence in your stories (no story first, then drafts only, essential before desirable). Without role profiles, or once every criterion has two confirmed stories, it asks about your weakest competency as before.
- Interview: new "Timed panel" practice under "Answer aloud". Pick a role profile, how many questions (5 by default) and the time for each (3 minutes by default). The questions come from the role profile's person specification, then from the stories you have, then from common questions. Each question shows a clock, and the summary at the end says how the panel was timed.
- Coach: interview readiness is saved once a day, and the "Interview readiness" card now shows your overall readiness and how each competency changed over the last 30 days (for example "+25"). The trend starts the day after you first open this version.

## 0.7.0 (2026-12-01)

- Job sites you watch (Employers page, the radar button): Udyoga checks a job site on each refresh and saves the posts that fit your rule. HSC Jobs (Northern Ireland: bands, Admin & Clerical, permanent or waiting list) and University of Leeds jobs (category, contract and words in the title) to start with. It reads politely: robots.txt, 10 seconds between pages, at most 12 a day.
- On Windows the background refresh's news now shows as a Windows notification.
- Career hand-off with a helper app on this computer (Settings, "Import career items from a helper app"): career items and career signals (job alerts, application updates) come in through a folder; LinkedIn messages ("Send via LinkedIn helper") and finished studio posts and carousels ("Send to helper") go out the same way. The helper sends or posts nothing until you press the button in it.
- Evidence: a weekly two-minute "what you handled" prompt replaces the monthly nudge; a quick win becomes a STAR story. Tailored CVs get a "Stories used" card, and the AI story line names up to four tagged standards.
- Database schema 15: the scam check and the reasons a LinkedIn thread was picked. Older databases gain the two columns on first open with nothing else changed.
- Linux release: the build installs GStreamer for the audio player.

- Evidence bank (Coach): tag a story with the standards it shows, as many as fit: the NHS Leadership and Management Framework (the September 2025 draft structure, three areas and nine standards, marked "check the final wording"), the Healthcare Leadership Model's nine dimensions, the six NHS Constitution values, or a role profile's own person specification, beside the twelve interview competencies. Evidence coverage shows each standard as no story yet, some evidence, or ready (two or more confirmed stories); tap a gap to capture a story already tagged for it.
- Capture a story with the date it happened. A story from over a year ago gets a soft hint to refresh the details while you still remember them.
- Stories for your supporting statement (each role profile): for every criterion, the stories that fit best, tagged ones first and then by shared words, with no AI. Use one in the supporting statement or at interview to copy it, tag it with the criterion and note where it went; each story lists where it was used, and you are warned when the same employer has already seen it.
- The challenging panel: the panel chooser describes it as "Firm panel: challenges claims, asks for evidence, interrupts politely. Never rude.", and with an AI its question plans now carry the engine's tone limits for that panel (needs `interview_engine` 0.5.0).
- Vidya story cards carry their tags (`tags: [{framework, item, title}]`) and `happened` date when a story has them; older readers ignore both.
- Database schema 14: story tags and dates on the story bank, and a new synced table for where each story was used. Older databases gain them on first open with nothing else changed.

- Privacy rule 4 for the interview camera is reworded to the shared engine's opt-in rule: video frames are not stored unless you opt in to a video take for that session (on that device only, never synced, backed up or sent to an AI, deleted after 14 days by default, with delete all). Udyoga does not record video takes: its rounds stay audio-only and every camera frame is still dropped.
- The interview simulator's engine (spoken rounds, Kokoro voice, Moonshine transcripts, the camera set-up check, question plans, probes, personas, processes and verified-quote scoring) moved into the shared `interview_engine` package, which Vidya will use too. Rounds, follow-ups and scores work as before. Each saved score now records the engine version that made it.
- Speech and face models on Linux, Windows and macOS now live in one folder shared with Vidya (`~/.local/share/pariksha/models` on Linux, `%APPDATA%\pariksha\models` on Windows). Models already downloaded move there once, after their checksum check, so nothing is downloaded again. Android is unchanged.
- Practise what Vidya asks: drills you hand to Udyoga in Vidya ("Practise in Udyoga") now show on the Interview page under **From Vidya** ("Vidya asked you to practise: <question>"), with a hint on Today while any wait. A tap runs the question as a one-question round aloud, scored on the criterion Vidya says it tests; a linked story from your bank is offered as the example to use. The score goes back to Vidya as a `udyoga.practise-results` plan row (`{"format":"udyoga-practise-results","version":1,"results":[{"id","day","score","max","summary"}]}`, newest first, at most 50, one per drill and day) on Udyoga's own scale: the framework level when an AI scored the answer, else evidenced 2, thin 1 or missing 0 out of 2. A request stays listed until it has a score from the day it was asked or later. Vidya's request row is never read as a progress report, and Udyoga's own plan readers ignore the results row.
- Vidya readiness: once Vidya reports on a role plan, the role's insight card and its role profile show "Vidya readiness: N weak, M missing". Essential criteria still weak or missing become cards in your next interview drills sent to Vidya (stable ids per role and criterion), and each goes once Vidya counts it covered. The drills card says how many there are.
- Approach this role (Career page, and each saved search's menu): pick up to three roles from your targets, saved searches or typed in, and each gets a card with eight sections: what the role is and its other titles; fit and gaps (the skills ESCO lists for it checked against your profile, gaps marked blocker, major or minor); ways in (apprenticeship, internal move, qualification, bank or temporary work, secondment); two or three stepping-stone roles with example titles and a "Search these jobs" button that opens role search filled in; pay and progression (NHS Agenda for Change bands where NHS pay applies, otherwise pay with its source and date); a checklist for studying how people got in, with a LinkedIn people search that only opens in your browser; first moves for the next 30 days with honest CV wording in the role's terms; and a career path from now through the stepping stones to the target and one step beyond, each with a timeframe and likelihood. The titles, skills, example titles and pay bands come from shipped and cached data with no AI; "Ask the AI" fills in the rest with any provider, and every AI part is labelled AI. Each section shows its source and date. Insights are saved and synced (one per role; Refresh asks the AI again), so they open again without AI. Compare shows two or three roles side by side (fit, time to reach, pay, first move), stacked on a phone.
- Study for this role: sends the role's gaps and first moves to Vidya as their own study plan ("Approach: <role>"), beside the main plan, each topic linked to the criteria it works on, with the role's criteria list. The plan stays Vidya format version 1; the new fields (`role`, `criteria`, and per topic `criteria` and `items`) are skipped by Vidya versions that do not know them.
- Career data with your own key (Settings, Career data): the National Careers Service job profiles API and Skills England's occupational maps API can add entry routes, pay and progression to role insights. Both are off without a key; keys stay in this device's keychain and never sync. Their Open Government Licence credit shows on each card that uses them (Skills England's attribution statement and link, without its logo).
- Data sources (Settings): one screen listing every credit: ONS SOC 2020 (Open Government Licence), ESCO, NHS Agenda for Change pay, NHS Health Careers (link only), the National Careers Service and Skills England (when on, with your key), and the job sites.
- Database schema 13: a new synced table for role insights. Older databases gain it on first open with nothing else changed.
- Saved searches (Jobs page): "Save this search" keeps a role search: the role, the titles switched on or off, Exact title only, task and tool chips, words and employers to leave out, and places (your profile home areas unless you set others). Saved searches sit in a row of chips under the search box, each with how many jobs on your list are new since you last opened it. Tap one to run it in "Search job sites" (that marks it looked at); its menu edits, renames or deletes it. They sync between your devices.
- The routine refresh now runs your saved searches instead of the flat list of search terms: each one's titles (closest first, its role always first), its words and employers to leave out, and its places. Each job site gets no more search terms per place than before, shared out among the searches in turns. With no saved searches it searches your profile's terms as before.
- Your existing search terms (keywords, else target roles, else current role) become one saved search each, for that exact title only, once, so the jobs found do not change until you open a search and switch the other titles on (or turn Exact title only off in its menu). A search term added to your profile later becomes an exact-title saved search the same way; one taken out removes its saved search, unless you have changed that search.
- Role families: a title whose last word is only a synonym of the role's ("AI Coach" for "Digital Training Facilitator") is now a related title, switched off by default, unless it shares another word with the role ("ICT Instructor" does: ICT and digital are the same field). Titles ending in the role's own head word, or one the role already uses ("Clinical Systems Trainer" for a training facilitator), stay close.
- Role search (Jobs page): the search box now has two modes. "Filter my jobs" works as before. "Search job sites" takes a role, shows the titles the same work goes by as chips with the reason for each (close titles on, related and further-away ones off), an "Exact title only" switch, AI suggestions only when you press "Suggest more (AI)" (always labelled AI), and, when ESCO knows the role, optional task and tool chips. It then asks every job site that covers your countries and home areas, live, with a line per site. Words and employers or agencies to leave out are set per search, with no limit, and your profile exclusions still apply. Results are ranked by title match (the exact title, then a family title, then the rest), then by fit, and each says which title matched and why. The same job on several boards is one card with each board's link; save one or all.
- Job sites are no longer limited to the first four search terms. A role search asks each site about at most six titles (closest first; fewer for Remotive, Jobicy, Platsbanken, USAJOBS and Jooble) and reuses an answer for 15 minutes; the routine refresh sends the same terms as before. NHS Jobs keeps a result whose title holds any searched title, so "Clinical Systems Trainer" is no longer dropped for "Digital Training Facilitator" (Exact title only keeps the strict check).
- Duplicates across boards: a job already on your list from another board (same title, employer and town, written a little differently, and the same closing date when both give one) is no longer added a second time.
- Role families (groundwork for role search): one role becomes the titles the same work is advertised under, each with its reason and how close it is: titles in the same SOC 2020 unit group, head-noun synonyms ("Digital Training Facilitator" also as "Digital Trainer"), and, when online, ESCO's other titles and narrower occupations, cached on the device and used only when they agree with the SOC match. An optional AI suggestion is always labelled. ESCO skill lists per role are kept for later "search tasks and tools" chips.
- Udyoga now ships the full ONS SOC 2020 coding index (version 14, about 29,000 titles, 188 KB compressed) instead of a health-admin and IT subset, so any job title can be coded. A facilitator now matches trainers, an officer matches administrators and coordinators, and "training" no longer matches rail jobs.
- Career file on every device: the device with your career folder shares `settings/udyoga.json`, your Vidya plans (`settings/vidya-*.json`) and recipes (`recipes/*.json`, each up to 512 KB) with your other devices through end-to-end-encrypted sync when you tap Read now (and on each routine refresh). A device without the folder applies the settings, uses the recipes when no Recipes folder is chosen, and passes the plans to Vidya. Documents, CVs and notes never travel. Settings, Career file, says whether it came from this folder or from sync, when and from which device, and can remove it from sync.
- Answer aloud (Interview page, and on every practice round): the interviewer reads each question aloud in a British English voice and you answer by voice, or type any answer instead. Before each answer you see what the question tests. After it: your transcript, and how you said it (pace, pauses, approximate fillers, time before you started, length) against usual ranges, never as a score. Re-take any answer and play take 1 against the latest. With an AI, one strength and one fix on what you said; only the transcript is sent. A set of common questions works with no AI at all. Before the round: a microphone check, and each speech model offered for download with its size. Everything runs on the device; recordings stay on it, are deleted when you leave the round (or with Delete all recordings) and never sync; only the transcript is saved with the round.
- The interviewer follows up: after each answer it checks, on the device, which parts a panel listens for are missing (the situation, what you yourself did, a measure, the result, what you learned, who else was involved) and asks about the first one, at most twice per question: "What did you yourself do?", "How did you measure this?", "What did you learn?", "Who else was involved?", "What would you do differently?". With an AI, it writes a plan for each question first (what it tests, what to listen for, its own follow-ups), sent the questions only; without one, built-in plans work the same way.
- Panels and levels: a friendly, neutral, probing or quiet panel (the quiet one says nothing between answers and leaves longer silences, which is normal in real panels), and five levels from Rehearsal (untimed, no follow-ups) to Tough (two follow-ups, three-quarters of the usual time). At levels 4 and 5 the interviewer may stop an answer that runs over time, politely, and ask you to sum it up in one sentence.
- End-of-answer silence is a round setting, 3 to 10 seconds (5 by default), so a pause to think does not end your answer.
- Rehearse a whole process (Interview page): NHS-style (screening call, panel with a values question, optional presentation), Civil Service-style (optional reasoning test practice, a blended behaviours and strengths interview, presentation) and private sector (recruiter screen, a technical or case stage with a timed exercise, final interview). Each stage has its own clock, a settler question and the "I may interrupt you to keep to time" opening, and starts with what the stage before it left to fix; its follow-ups go after what you missed earlier. Exercises: a made-up in-tray to put in order, a spreadsheet task set out in text, and reasoning questions labelled "Practice format, not the real test". Presentations get a preparation clock and a notes box (kept in memory only). Every template is editable: stage names, panels, times, the brief and the questions.
- Role profiles (Interview page): paste an advert and person specification and your AI lists its essential and desirable criteria (only the advert is sent), or type them in; every criterion can be edited. Pick how the panel scores: NHS values (N/O, then 1 to 4), NI HSC values-based, Civil Service Success Profiles (1 to 7), HSE Ireland competencies or private-sector competencies, each with its scale and anchor text, marked as how panels commonly score. The criteria become the round's questions and follow-ups; criteria assessed only by the application or a test are not asked aloud.
- The debrief (after a spoken round, on every practice round and each process stage): coverage first, every essential criterion evidenced, thin or missing, and a missing one flagged as likely to make you unappointable. With an AI, each criterion is scored on the framework's scale with the line of your transcript it rests on; a score whose quote is not in the transcript is dropped and the criterion reads as not observed, never guessed. Only transcripts and criteria are sent. Then one strength and one fix per answer, no percentages, and lines to recover with ("Can I come back to that with a better example?"). Without an AI, coverage comes from the device's matcher.
- Save a good practice answer to the story bank, marked "From practice" with the criteria it evidenced, as a draft to check.
- A process is saved as you go, with what each stage covered and carries forward (text only, synced like rounds), so you can stop and carry on later from the Interview page. A process can use a role profile for its panel stage.
- A follow-up answered aloud shows how you said it, as the main answer does.
- Speech is written down by Moonshine through sherpa-onnx, straight from memory: about 0.4 s for 10 s of speech on a laptop, keeping "um" and "like". Whisper and its FFmpeg libraries are gone, which makes the Linux build 14 MB smaller and drops about 15 MB per Android ABI. The interview lab offers to delete the old Whisper models.
- The interviewer voice now says inflected words its word list lacks ("tasks", "asked", "prioritised") instead of skipping them.
- Android releases are split per ABI, so each APK is smaller: `-android.apk` for 64-bit phones, `-android-armeabi-v7a.apk` for older 32-bit ones. The updater fetches the right one.
- Camera setup check (optional, before a spoken round or stage, and from the Interview page): off every time until you turn it on, with a red "Camera on" pill that turns it off in one tap. It checks your face is in the picture and near the middle, head and shoulders fit, the light is in front of you (it spots backlight), the camera is near eye height and the picture is steady, each with a green tick or one plain tip. Show or hide your own picture. During the round, if you ask, a quiet note when you leave the picture for more than 3 seconds, and an optional "looking at the lens" hint taken only from where your face sits in the picture. Frames are looked at on the device and dropped: never saved, sent or synced. It reads no identity, expression or eyes, and scores nothing; setup notes at the end of the round are information only and the debrief is the same with the camera off.
- Interview lab: deleting the interviewer voice also deletes its ready-made clips, and Clear voice cache empties them on its own.

- Read this page: in Udyoga's browser (desktop and Android), one button reads the open page's text and schema.org markup into a job, a person and an employer, each shown for you to check, edit and tick before anything is kept. Pages with little text (canvas or PDF-like) can be read from a screenshot: Tesseract on Linux and Windows when you have installed it, Google ML Kit on Android only after you agree (it sends Google usage information), or your AI when its model reads images (Claude API, Gemini, Claude subscription).
- Site recipes: JSON files in a folder you choose (Settings, Recipes) teach Udyoga one site each. Fetch recipes read jobs in the background through the politeness layer (robots.txt, a gap between requests, a daily cap, pages read once a week) and are refused for LinkedIn, Indeed and Glassdoor. Browser-read recipes read pages you open. Assist-fill recipes type a draft you approve into one text box after a dry run, never press Send or Submit, and stop at the daily cap (15 a day on LinkedIn whatever the recipe says). Udyoga ships no recipes; docs/recipes.md is the schema, with a made-up example.
- Fill a text box can start from a draft Udyoga already wrote: the LinkedIn studio's connection notes and messages, and the drafts and intro messages written for a conversation or a contact. You still approve the text and see the dry run first.
- Assist-fill daily caps now count across all your devices, so LinkedIn's 15 a day holds on the account, not on each device. The 15 is shared by every LinkedIn recipe together, and fill counts older than a week are pruned.
- Background refresh on Android is now off until you turn it on; Udyoga offers it once after your profile is set up.
- Background refresh on Linux: the README and the Settings card now say plainly that the timer runs only while you are logged in to a desktop session. It does not run over SSH or on a machine without a screen.
- Interview lab (Settings, Developer, off by default): a test bench for the coming interview simulator. It downloads the speech and face models only when you ask (size, source and licence shown first; each checked against its SHA-256; delete any time), records 10 seconds from the microphone, finds the speech, writes it down with Moonshine, reads a sentence aloud with a British English voice, and draws a box round your face from the camera. Everything runs on the device; recordings stay in memory and camera frames are never stored. Measurements are in docs/interview-spike.md.

- Fit scores rebuilt: whole-word matching, skills counted as a share, pay compared only in the same currency, and location, seniority and eligibility now count. Scores update when your profile changes; the job page shows why.
- Who can apply: Udyoga reads adverts for no sponsorship, nationals only, right to work or residence, security clearance, required languages and essential local experience, quotes the line, and weighs it against your rights to work. Exclusions you set hide jobs entirely.
- Right to work and languages on the Profile page, with a countdown for any visa that ends and Today reminders 18, 12, 6 and 3 months before.
- UK licensed sponsors: a badge on jobs and employers on the GOV.UK register of licensed sponsors, refreshed at most once a day.
- To-do list: add, edit and tick off to-dos with due dates on the Growth page; due ones show on Today.
- A settings/udyoga.json file in your document folders sets targets, rights to work, passports, languages and to-dos.
- Refresh: a failed check no longer counts as checked; only changed jobs are rewritten, and your status and dismissals are never overwritten; the AI search runs on one device at a time.
- Adzuna jobs show "Jobs by Adzuna"; Settings explains that the free tier is for evaluation under Adzuna's terms.
- Saved reports are pruned past a cap; a bad reply from a job site is told apart from "not reachable".

- Explore (new tab under Jobs): every country screened against your passports, rights to work, languages, job codes and pay, as Ready, Possible, Later or Blocked, each with its reasons and blockers. Country pages show each route's pay thresholds and requirements with the source and the day it was read (unverified ones say so): UK Skilled Worker and Health and Care with the SOC 2020 going rates and the Temporary Shortage List cut-off, Ireland's employment permits, the EU Blue Card in Germany and the Netherlands, Singapore's Employment Pass, Canada's latest Express Entry rounds, and basics for Australia, New Zealand and the Gulf states. The UK table and the Canadian rounds refresh from GOV.UK and IRCC.
- Your job titles are coded as UK SOC 2020 (from the ONS coding index) and ISCO-08 (from ESCO), with the UK pay floor for each code.
- AI avenue assessment per country (live adverts, pay against living costs, the route, blockers, pushback and a confidence) and a prep plan timed to your right-to-work end date, with a qualification planner. Plan steps become to-dos or go to Vidya as their own study plan.
- Route tracks: work several routes side by side, each with a trigger and dated milestones; milestones can become to-dos and show on Today when due.
- More job sources, with no key: Sweden's Platsbanken (JobTech), Norway's arbeidsplassen.no (NAV) and UN jobs from unvacancies.org. With your own key (kept on this device only): USAJOBS and Jooble (one key per country). Each source is credited where its terms ask.
- Employers you watch (Jobs page): list the employers you want to work for. NHS employers are matched on NHS Jobs by name and other names; others are read from their job board's public API (Greenhouse, Lever, Ashby, SmartRecruiters, Workday), or from the job markup on their careers page at most once a day, only where robots.txt allows. Their new openings show on Today. *Find employers near you* suggests NHS trusts, hospitals near your home areas (Wikidata), and Epic and Oracle Health customers, fetched from their public lists when you ask. The career file's watchEmployers list adds them too.
- Local radar: several home areas, each with its own radius and the towns you could commute to; job sites that take a place search each area. The career file's places can carry a radius and commute towns.
- Explore: *Add to targets* on a country page adds it to the countries the job sites search.

- Background refresh (Settings): the job sites, the employers you watch, the route tables and the sponsor register are checked while Udyoga is closed, every 15 minutes to once a day (6 hours by default). A notification tells you about new jobs and, once a day, to-dos that are due. On Android it is on by default and waits for a network and a battery that is not low. On Linux it is a systemd user timer and on Windows a Task Scheduler entry; both are added only when you turn the option on, and removed when you turn it off. The AI routine runs there only on the device that already runs it. Settings shows the last run, what it found and the next run. A background run and the open app never refresh at the same time.
- Find people: the communities list is UK-wide, with regional health innovation events for London, Greater Manchester, the West Midlands, Yorkshire and the Humber, the North East, Scotland and Wales.

- Send to Vidya (Coach page): when Udyoga and Vidya sync with the same account, the study plan goes straight into Vidya, and what you finish there shows on the Coach card with *Add to my profile*. Saving or copying the plan still works without sync.
- Sync: *Change server address* follows your sync server to another computer without signing in again; edits that clashed with another device's are kept for you to bring back; the Sync card shows changes waiting to send.

## 0.6.0 (2026-11-15)

- A new look across the app: calmer cards with thin borders, numbers that roll to their value, a glow on the next deadline, quicker page changes, and less motion when your system asks for it. Ctrl+K (or the search button) jumps to any page or action.
- Navigation in five places: Today, Jobs (with Applications), Network (Conversations, Contacts, Find people, LinkedIn), Prepare (Interview, Coach, Growth) and You (Profile, Career, Settings).
- Conversations (new): every exchange with a person as a chat thread, on e-mail, LinkedIn, Bluesky, phone or in person. The top of each thread says who, their role, the channel and where you found them. For LinkedIn, Udyoga copies your message and opens LinkedIn; you send it and log it. Filters for replies waiting and follow-ups due, a Screener for people you have not saved, and a gentle warning when you send a lot on LinkedIn in a day.
- E-mail: connect Gmail, iCloud, Yahoo, Fastmail or any IMAP server with an app password. Only mail to or from people you saved is kept. Send and reply from a thread; an alert on Android when a saved contact replies.
- Contacts: where you found each person and why you may contact them, a suggested first line saying so, *Forget this person*, *Do not contact*, keep-in-touch reminders and merging of duplicates.
- LinkedIn ZIP import now brings in your messages and invitations as threads, and shows who you already know at the employers you are applying to.
- Find people (new): search links by role, employer and place, named contacts from job adverts, Bluesky search by topic, and a list of NHS and digital-health communities and events.
- Post plan: weekly times to post, with a reminder; you post on LinkedIn yourself, or on Bluesky when you press Post.
- Today: replies waiting and people to keep in touch with.

## 0.5.0 (2026-11-15)

- Find and apply inside the app: the official NHS Jobs feed, an in-app browser for the job site (you sign in and submit yourself), an answer pack for the form, and a copy of each advert and application kept with it. Offer-to-start stages with a checklist; warnings for stale or suspicious listings.
- Coach (new page): add the folders that hold your CVs, references and notes on this device. Udyoga reads each document once, fills an empty profile from your CVs and asks you to confirm wherever your documents disagree or leave a gap.
- Daily check-in at a time you choose: one question about your day (a reminder on Android, a Today card everywhere). Your answers become draft interview stories, wins and skills; a story bank shows how ready you are for each competency.
- Job page: the pay change against your current pay, gross and after tax, NI and pension, with the rent difference when you move (Agenda for Change points for England 2026/27 and NI 2025/26 built in). Employer research: the systems staff use, staff survey and inspection evidence with sources, risks and questions to ask the panel.
- Vidya: save a study plan for Vidya from what you still need, with your stories as review cards; paste Vidya's portfolio back to mark finished learning done.
- Jobs added by link keep their closing date and salary.
- Linux needs WebKitGTK 4.1 (webkit2gtk-4.1) and libsoup 3 for the in-app browser.

## 0.4.7 (2026-11-10)

- Windows: the installer always uses its own folder. Other Brahma apps used to share its installer id, so an older install could sit in another app's folder; install this version to put it back in its own. Your data is not touched.

## 0.4.6 (2026-11-06)

- The side panel on wide windows scrolls when the window is too short to show every screen, with
  the touchpad, mouse wheel or a drag. Before, the last screens were cut off.
- Application cards: a long follow-up label no longer spills past the edge of a narrow card.

## 0.4.5 (2026-10-28)

- Application board: active applications as a column per stage. Drag a card to move it (hold it
  first on a phone) or use its menu, which can also close it. Wide windows open on the board; the
  list is a tap away.

## 0.4.4 (2026-10-28)

- Everything in 0.4.3, whose Windows build failed: the Windows app builds again with the newest
  Visual Studio compiler.

## 0.4.3 (2026-10-27)

- Several CVs: import up to eight tailored versions at once and the AI merges them into one master
  profile (each job once, every skill, the most recent details), adds the roles they aim at to your
  targets and lists the versions on the Profile page. Certifications you hold go to Growth as done.
- Ideas and wins on the Growth page: jot down an idea, a tip or a win in seconds. The AI reads them
  with your profile in every request; an idea can become a goal.
- LinkedIn data import on the Growth page: import the ZIP LinkedIn sends you. It fills gaps in the
  profile, turns recommendations into wins, adds recent applications, saved jobs and useful
  connections, and never doubles anything. Read on the device; nothing is fetched from LinkedIn.

## 0.4.2 (2026-10-27)

- ChatGPT subscription (Linux and Windows): use the Codex you have installed, signed in to your own
  ChatGPT plan, for every AI feature instead of an API key. Like the Claude subscription, access
  lasts 24 hours and Udyoga asks to renew it at the next start; it never sees your login. Codex
  cannot read PDFs, so paste a CV's text when using it.

## 0.4.1 (2026-10-25)

- LinkedIn: the week plan and repurpose tools now pick from the hook formulas too (only the post
  writer had them).

## 0.4.0 (2026-10-25)

- LinkedIn studio: profile score and rewrite, post writer, comment writer, connection notes and
  follow-ups (also from a contact), inbox triage, replies to comments, week plan, post audit,
  carousel (with a PDF to upload) and repurposing. Everything is a draft for you to post by hand,
  in your own voice (set it on the page). A human check cleans each draft of dashes, invisible
  characters and stock phrases and scores it on five checks; it also runs on a CV and cover letter.
- Claude subscription (Linux and Windows): use the Claude Code you have installed, signed in to
  your own plan, instead of an API key. Udyoga's access lasts 24 hours and it asks you to renew it
  at the next start; it never sees your Claude login.
- Updates: Udyoga checks for a new version at start and asks before installing. Settings > Updates
  has a switch to turn the start-up check off and a Check now button.

## 0.3.1 (2026-10-25)

- Phones get new navigation: a floating dock that scrolls through every screen (the "More"
  sheet is gone) and a side panel listing them all with what each is for. Swipe right on any
  page, or tap the dock's menu button, to open it; Back closes it.

## 0.3.0 (2026-10-24)

- In-app updates: Settings > Updates finds a newer release on GitHub, downloads it, checks it against
  the release's SHA256SUMS.txt and installs it (Android's installer, the Windows setup, or the Linux
  `install.sh`). Today also points to a waiting update. Release builds only.
- Gemini as a second AI service: add a free key from Google AI Studio in Settings (the key is
  checked before it is saved) and every AI feature works with Gemini 3.8 Flash or 3.5 Flash-Lite,
  web research through Google Search and URL context included. With keys for both, choose the
  model in Settings.

## 0.2.0 (2026-10-24)

- n8n lead workflow: connect your own n8n (Settings) and a job's Contacts card can ask it for
  recruiters, hiring managers and agencies. A ready-made workflow and a study of what LinkedIn
  allows are in `docs/n8n`. It uses search-engine results and Claude; you send every connection
  request yourself.

## 0.1.0 (2026-10-24)

First test release.

- Profile from an imported CV (PDF, Word, text), with targets: roles, countries, places, work modes.
- Jobs from Adzuna, Reed, Remotive, Jobicy and Arbeitnow, refreshed every few hours, merged across
  sites, with a quick fit score; optional AI web search.
- Fit assessment, tailored CV and cover letter (Word and text export), applicant-tracking keywords.
- Applications by stage with follow-ups, No reply after six weeks, AI-drafted chasers, thank-you
  notes and feedback requests; reminders to Google Calendar or an `.ics` file.
- Contacts found from public pages or added by hand, with LinkedIn search links and drafted messages.
- Interview practice in five modes with on-device answer measures and a seven-dimension AI review.
- Career assessment, career map of five to eight paths, and growth goals for certifications and
  courses.
- Look: azure canvas, tilting cards, floating pill navigation, depth page transitions, hero logos;
  Inter and Plus Jakarta Sans bundled (SIL OFL).
- Sync and security from Brahma: encrypted database, end-to-end encrypted sync, one account across
  the suite.
