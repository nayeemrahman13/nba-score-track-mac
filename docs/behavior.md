# Score behavior

`NBAClient` fetches scores. `NBAService` publishes each date separately. `BoxScoreCache` stores final box scores. `LogoCache` caches downsampled team logos. `ScoreboardSnapshotCache` persists a cold-start snapshot.

The league endpoints are unofficial and can change without notice.

## Dates

A requested date is a local Gregorian calendar day.

The day starts at local midnight and ends before the next midnight.

A daylight-saving day of 23 hours or 25 hours uses those same bounds.

The client loads each Eastern league date that overlaps the local day. Eastern time is `America/New_York`.

Two local days that need the same Eastern date share one in-flight request.

The local day is published only when every Eastern date it needs has succeeded.

The live CDN file is `todaysScoreboard_00.json` on `cdn.nba.com`.

The client uses that file for the current Eastern date and for the Eastern date 12 hours earlier.

The CDN `gameDate` must equal the requested league date.

If that check fails, or the CDN request fails, the client loads `scoreboardv3` from `stats.nba.com` for the same league date.

A cancelled request does not use that fallback.

The NBA stats URL sets `LeagueID=00`.

An empty CDN scoreboard with a matching date is success. The client does not call the stats feed for that response.

Outside the live CDN window, the client uses only the stats feed.

CDN scoreboard and box-score requests send conditional `If-None-Match` and `If-Modified-Since` headers when a validated response is cached in memory, reusing the cached decoded response on `304 Not Modified` without re-decoding JSON. The in-memory conditional cache is bounded to 24 entries and 8 MiB (enforced across concurrent evictions and revalidations) and is never used for `stats.nba.com`.

An HTTP failure throws. It does not become an empty schedule.

An invalid date key throws.

A response with more than 64 games throws.

A malformed game is dropped. The other games in that response stay.

If every game in the response is malformed, the request throws.

An empty game list is a successful empty day.

A game with no usable UTC tipoff is malformed.

After a successful fetch, games outside the local day are removed. That day can then be empty.

Duplicate game IDs fail that local date. The previous games for the date stay.

A failure keeps that date's last games and its last update time.

Leader updates write only the date that started them.

A newer scoreboard for that date drops an in-flight leader result.

Requests send a browser user agent, `Accept: application/json`, an `Origin` of `https://www.nba.com`, and a `Referer` of `https://www.nba.com/`.

Each request times out after 8 seconds. Each resource times out after 12 seconds.

Each host allows 4 connections. The app uses one session for the scoreboard and another session for box scores.

The sessions are ephemeral and ignore the HTTP cache.

## Score selection

The scoreboard decides which games exist and when they tip off.

For status, period, clock, and score, the app keeps the later of the scoreboard and the box score.

The app compares the two states in this order. The first difference decides.

1. Compare status in this order: upcoming, live, final.
2. Compare period. A higher period is later.
3. Compare the clock when both clocks parse. Less time remaining is later.
4. Compare the combined score only when the game is not final. A higher total is later.
5. If the row is final and the earlier steps tie, treat the rows as the same moment.

At that tie, the scoreboard totals remain, even when the points differ.

The app stores a newer box score and applies it on later scoreboard updates until the scoreboard is no longer behind.

A box score behind the displayed state is ignored. Its player leaders are ignored too.

Player leaders update when the box score matches the displayed state or is later than that state.

The app also requests a box score for an upcoming game whose tipoff time has passed.

Each date requests at most 3 box scores at a time, prioritized dynamically: expanded live/upcoming games first, then other live/upcoming games, then expanded finals, then other finals.

Confirmed final games whose scoreboard and box-score totals match and whose leaders are already populated are skipped on subsequent polls until their 6-hour TTL expires or an official score correction arrives.

## Player leaders

A positive `personId` becomes the ID `nba:` plus that number.

Any other player uses `roster:<team>:<index>`. The index is the roster index from before the leader sort.

A repeated ID becomes that ID plus `:duplicate:` plus the same index.

The ID is assigned before the sort. A later change in rank does not change the ID of a player who has no NBA ID.

Leaders sort by points, then rebounds, then assists, then steals, then blocks.

When points, rebounds, assists, steals, and blocks all match, a player with minutes comes before a player with no minutes.

The remaining tie uses the player name.

Each team shows at most 3 leaders.

A missing player name is shown as **Unknown**.

A cached player with no ID is shown as `legacy:<team>:<index>` until a refresh replaces the record.

In the row, the away team is above the home team. The leaders use that same order.

When both teams have no leaders and a fetch is running, the expanded row shows **Loading leaders…**.

When both teams have no leaders after the fetch, the expanded row shows **Leaders unavailable**.

## Broadcasters

The live CDN scoreboard does not include national TV.

When any game on a league date has no stored broadcaster (positive or negative cache), the client loads the stats feed for that date in the background.

It starts that load at most once every 30 minutes per league date.

Games confirmed to have no national broadcaster on the stats feed are negatively cached for 6 hours so local-only games do not re-trigger background stats calls every 30 minutes.

A failure of that load does not fail the scores.

A broadcaster from that load appears on a later scoreboard refresh.

The same game ID keeps one broadcaster on every day.

Both feeds pad status text. The app trims that padding.

A missing broadcaster stays blank.

A national name whose letters include AMAZON is shown as **Prime Video**.

## Polling and connectivity

Polling and the footer's 15-second `TimelineView` run only while the menu bar window is visible and the network path is satisfied (`NWPathMonitor`).

While hidden or offline, polling and in-flight refreshes or box-score enrichments are cancelled and follow-up scheduling is suppressed (zero background timers or network requests).

While visible and online, the poll waits until the current foreground refresh finishes, resumes any leader enrichment interrupted while hidden, and sleeps only the remaining freshness window (clamped between 1 second and the interval below).

| Window | Condition | Wait |
| --- | --- | --- |
| Visible | At least one live game | 15 seconds |
| Visible | No live game and no error | 60 seconds |
| Visible | No live game, and at least one date has an error | 30 seconds |
| Hidden | Any | Paused |

A live game on any loaded day selects the live row, even when another day has an error.

The visible wait of 30 seconds is only the loop wait. A failed date has its own retry wait.

The first failure waits 30 seconds. Each later failure doubles the previous wait. The wait stops at 5 minutes.

A successful date keeps its own interval. It does not use a failed date's retry wait.

Automatic retries pause while offline (`NWPathMonitor` reports unsatisfied). When connectivity transitions from unsatisfied to satisfied, failure backoff and attempt timestamps reset, and visible windows refresh immediately.

The foreground refresh lane loads **Today**, **Yesterday**, and any already-loaded tracked day with live games.

Once **Yesterday** is settled (loaded with no errors, all games final or empty, and at least 3 hours past local midnight) and not selected, its refresh interval rises to 30 minutes.

Future days (+1, +2, +3) load purely on-demand when selected in the day strip, each in its own decoupled lane so a slow `stats.nba.com` future request never delays **Today** or blocks the refresh button when returning to **Today**.

**Today**, the selected day, and any day that contains a live game use the loop wait as their refresh interval.

Unselected non-live **Yesterday** (before settling) refreshes at most every 5 minutes.

When no refresh is running, a manual refresh skips the freshness wait and the failure wait for the foreground lane (and the selected future day, if one is selected).

When a refresh is already running, the manual refresh waits for that refresh.

The running refresh then checks freshness once more. That extra check still uses the freshness wait and the failure wait.

Wake, a clock change, a time zone change, and local midnight clear the freshness times and update `day`. If a refresh is in flight they schedule a follow-up check; if the window is visible and online they restart polling immediately (otherwise the cleared freshness ensures the next open or reconnect refreshes immediately).

Opening the window selects **Today** and starts polling when online. Closing the window pauses polling. Changing the selected day restarts polling when visible and online.

The refresh button is disabled while the active lane for the selected day is loading.

## Caches

### Box score cache

The cache stores a box score only when the game is final on both feeds and the two team totals match the scoreboard.

An in-progress box score is not written.

Entries expire after 6 hours.

The directory is `NBAScoreTracker/boxscores-v2` inside the user caches directory.

Older cache directories are not read.

The disk cache holds at most 100 files and 16 MiB.

Each file is at most 256 KiB.

Reads check in-memory entries first without touching disk. Writes update tracked entry sizes and prune immediately when entry count, byte budget, expiry, or 5-minute maintenance thresholds are crossed. Reads prune at most every 5 minutes.

The prune looks only at JSON files.

It deletes expired files, symbolic links, and files that are not regular files.

It deletes files larger than 256 KiB, and files whose names are not game IDs.

### Team logo cache

`LogoCache` replaces `AsyncImage` with a synchronous in-memory `NSCache` (limit 48) backed by a disk cache in `NBAScoreTracker/logos-v1` inside the user caches directory.

Downloaded logos are capped at 512 KiB and downsampled via ImageIO to at most 66 px before caching in memory and writing PNGs (max 128 KiB each) to disk.

Disk logo cache entries are namespaced by league (`nba` / `wnba`), expire after 30 days, and are bounded to 64 files and 4 MiB total. Failed downloads observe a 60-second cooldown before retrying.

### Cold-start scoreboard snapshot

`ScoreboardSnapshotCache` persists a debounced (≥ 10 seconds), atomic snapshot of loaded scoreboards, update timestamps, and accepted game progress provenance (`progressByGame`) to `NBAScoreTracker/snapshot-v1.json` inside the user caches directory.

Snapshots are capped at 512 KiB, namespaced by league, expire after 6 hours, and reject symlinks, unparseable `gameTimeUTC` values, or malformed records.

On cold launch, `NBAService` hydrates tracked days and their progress provenance from a valid snapshot immediately without populating attempt timestamps, so the first open paints last-known scores on frame 0 without letting a lagging first refresh move scores backward.

## Request limits

The client stops a download at 2 MiB.

A `Content-Length` above 2 MiB cancels the response before the body is read.

The client also stops reading when the next bytes would exceed 2 MiB. A missing or short `Content-Length` does not raise that cap.

These fields use the following UTF-8 limits:

| Field | Limit |
| --- | --- |
| Game id | 1 to 20 digits |
| Team code | 2 to 4 uppercase letters |
| Games in one response | 64 |
| Players on one team | 64 |
| Status text and broadcaster | 256 bytes |
| `gameTimeUTC` | 64 bytes |
| Game clock | 32 bytes |
| `name` and `nameI` | 128 bytes each |
| Position | 16 bytes |
| Minutes | 64 bytes |

A box score with no players, or with more than 64 players on a team, fails.

## Window

The window lists five local days: **Yesterday**, **Today**, and the next three days.

**Yesterday** and **Today** use those words. The other days use an abbreviated weekday.

Every open of the window returns to **Today** and closes **Settings**.

The service tracks all five days. Each day keeps its own loading state, empty state, error, and last games.

A red dot marks a day with a live game.

Command-Left and Command-Right change the day.

Command-R refreshes the scores.

Command-Comma opens **Settings**. Escape closes **Settings**.

**Settings** replaces the score list in the same window.

Launch at login is reloaded when **Settings** appears and when the app becomes active.

The footer shows the update time for the selected day.

The footer reads **Not updated since** that time when the day has an error or the update is older than 120 seconds.

The first load of a day shows static placeholders shaped like score rows.

A failed first load shows **Scores unavailable** and **Try again**.

A later failure keeps the games and shows **Couldn't refresh**.

A successful empty day shows **No games** with the day name.

When the selected day has no update time and a load is in progress, the footer shows **Loading scores…**.

When the selected day has no update time and no load is in progress, the footer has no status text.

Live rows and final rows are buttons. Upcoming rows are not buttons.

Expanded leaders stay open when a game moves among **Live**, **Upcoming**, and **Final**.

Changing the day, or expanding a row, uses a spring with response 0.3 and damping fraction 1.

**Reduce Motion** removes that spring.

A score change does not animate.

Tipoff times use the local time zone.

## Updates

Sparkle 2.10.0 checks for updates.

Automatic checks are on at first launch.

Automatic download is off until the user turns on **Install updates automatically** in **Settings**.

The button reads **Check for updates…**. When an update is ready, the button reads **Install update…**.

The app reads `appcast.xml` from the latest GitHub release of this repo. [Prepare a public release](releases.md) covers signing and publishing.

Sparkle does not send a system profile.

## Debug league override

A debug build launched with `NBA_LEAGUE=10` uses the WNBA feeds.

The scoreboard is `todaysScoreboard_10.json` on `cdn.wnba.com`.

The box score is `boxscore_<id>.json` on that same host.

The stats fallback sets `LeagueID=10`.

Release builds ignore `NBA_LEAGUE`.

The league 10 scoreboard on `cdn.nba.com` is a 2020 Finals game. The debug override does not read that file.
