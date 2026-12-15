# Search plans and the archive of closed jobs

Udyoga can run several job searches side by side. Each one is a **search
plan** with its own places, countries, job titles, commute limit, visa
needs and timing. When an advert closes, its job moves to the **archive**,
with a note of what you did about it.

## 1. Search plans

### What a plan holds

- **Name** and **priority**. An *immediate* plan is searched first, and
  Udyoga sends a notification when it finds new matches. A *backup* plan is
  searched when it is due.
- **Search every**: how often to search, in minutes.
- **Job titles**: leave empty to use your profile's roles and keywords,
  best fit first.
- **Countries**: two-letter codes such as `GB` or `IE`. Leave empty to use
  your profile's countries.
- **Places**: one per line, as `place | miles | commute towns`. Leave empty
  to use your profile's home areas.
- **Longest commute** and the **commute table**. The table lists towns or
  stations with the door-to-door minutes from home, one per line, as
  `Town = 25`. A job in a town over the limit is left out. A town that is
  not in the table falls back to the miles around each place.
- **Needs visa sponsorship**: in the UK, only jobs at employers on the
  register of licensed sponsors are shown for the plan. Jobs in other
  countries are kept, because the register covers the UK only.
- **Show the sponsor badge**: marks licensed sponsors without hiding other
  jobs.

### On the Jobs page

The **Search plans** row shows each plan as a chip with its new matches.
Hold the pointer over a chip, or long-press it, to see when it was last
searched and when it runs next.

- Tap a plan to show only the jobs it found. Tap it again, or **All
  plans**, to show everything.
- Use the plan's menu (the three dots) to **Search now**, **Edit**,
  **Pause** or **Remove** it.
- **Search all now** runs every plan that is not paused.
- **Add plan** opens an empty plan.

With no plans, Udyoga runs one search from your profile, every six hours,
as before. It shows as **My search**. When you add your first plan, it
takes over from **My search**.

### Timing

- While Udyoga is open, it looks every five minutes for a plan that is due.
  A plan is never searched more often than every five minutes.
- In the background, phones allow a search every 15 minutes at the
  shortest, and often wait longer.
- Each plan's last run is synced, so a plan searched on one device is not
  searched again on another until it is due.
- Job sites with a daily quota (such as Adzuna) are asked at most once an
  hour for each plan, unless you press **Search now**.
- Udyoga sends back the date and tag a site gave the last time
  (`If-Modified-Since` and `ETag`). A site that has nothing new can then
  answer with a short "not modified". Greenhouse, Lever and SmartRecruiters
  support this; NHS Jobs does not.

Bayt, GulfTalent, Naukri, Indeed and LinkedIn are links only. Udyoga never
fetches them, and a test checks this.

### In the career file

A career file (`settings/udyoga.json`) can list plans under
`targets.plans`. Plans from the file are added on every device. A plan you
removed is not brought back, and a pause you set is kept. A file plan
changes only when the file's version of it changes. This example uses
made-up places:

```json
{
  "targets": {
    "plans": [
      {
        "id": "near-home",
        "name": "Near home",
        "priority": "immediate",
        "roles": "profile",
        "countries": ["GB"],
        "places": [{"place": "Exampleton", "radiusMiles": 15}],
        "commuteMinutes": 60,
        "commute": {"Sampleby": 25, "Farfield": 90},
        "everyMinutes": 30
      },
      {
        "id": "abroad",
        "name": "Abroad",
        "priority": "backup",
        "roles": ["Ward Clerk", "Medical Secretary"],
        "countries": ["AE"],
        "places": ["Sandport"],
        "needsSponsorship": false,
        "flagSponsors": true,
        "everyMinutes": 360
      }
    ]
  }
}
```

`roles` is either `"profile"` or a list of titles. `commute` is either an
object, as above, or a list of `{"place": "Sampleby", "minutes": 25}`.

## 2. The archive of closed jobs

### When a job counts as closed

Udyoga checks after each refresh. A job moves to the archive when:

- its **closing date** has passed;
- an employer's job board was read **in full** and the job is no longer on
  it. A failed or partial read never archives anything. A full read that
  lists fewer than half as many jobs as the last one is not trusted;
- its **advert page** answered "not found" (404 or 410), or said it is no
  longer accepting applications, on two checks at least 24 hours apart.
  Udyoga checks at most three saved jobs' pages a refresh, politely, and
  never pages on sites it does not fetch;
- it has **no closing date** and was posted more than 30 days ago (45 days
  outside the UK and Ireland).

You can also move a job to the archive yourself, or mark it as a
duplicate, from the job page's menu.

### What the archive shows

Open **Archive** on the Jobs page. Each job has a category and a one-line
note, for example "Closed 12 Dec. You saved it but did not apply." The
categories are:

- **Applied** (with how far the application got)
- **Saved, not applied**
- **Viewed only** (you opened the job page)
- **No action taken**
- **Withdrawn**
- **Rejected**
- **Duplicate**

Filter by category, by plan and by the month the job closed. **Restore**
brings a job back to your lists. A restored job is not archived again by
its closing date or age.

Archived jobs sync to all your devices and are never deleted for closing.
An application for an archived job stays on your applications board.

**Today** shows how many jobs closed this week before you opened them.
If that number is often high, consider searching more often.
