# Before publishing

What Roblox asks for before Deepbelt could be made public, and where the game stands on each point. It is a checklist, not a plan: nothing is published without the owner's explicit approval ([Vision](vision.md)), and the owner alone decides if and when.

- **Date:** Roblox's pages were read on 23 December 2026, and the game was checked as it was that day. Roblox changes these rules often, so read the linked page again before acting on a row.
- **What was checked:** Roblox's pages, and this repo's code and docs. Nothing was looked up in a Roblox account, so rows about account settings say "Not known".
- **Not legal advice:** this is a plain reading of Roblox's own pages.
- **Two words Roblox uses:** to *publish* is to upload the game to Roblox, where only its owner, and anyone the owner lets edit it, can open it. To *release* is to let other people play it. Most of the rules below are about releasing.

## In short

No rule was found that clearly needs a code change before a first release on computers and phones. One point is open: whether [music that starts by itself](#where-robloxs-pages-were-unclear) needs a check. What is missing, most important first:

1. **The content ratings** are still to do, and whether the owner's account has passed Roblox's checks isn't known. Nobody else can play before the age check, and players under 16 can't before the full ratings.
2. **Deletion requests** have nothing set up to answer them. The settings can only be filled in once the game exists on Roblox.
3. **The uploaded pictures and meshes** may be open for anyone on Roblox to use. Only the account's settings can say.
4. **Touch, gamepads, phones and saving between visits** have never been tried for real ([Known issues](known-issues.md#not-tested)).
5. **The game's page** has no icon, thumbnail or finished description.
6. **On a console,** Roblox asks for the chat window to be off. The game leaves it on.

## Checklist

**Met** means the game does it today. **Not met** means there is something left to do. **Doesn't apply** means the game has nothing the rule covers. **Unclear** means Roblox's pages don't settle it. **Not checked** means it has to be tried in the game first. **Not known** means it can only be seen in the owner's account.

### Releasing the game

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| To release to players aged 16 and over, and to trusted friends: an account in good standing at least 2 days old, an age check by face or ID, and an answer to one question about age-restricted content | [Create and publish][publish] | Not known | Do the age check. The answer to the question is No | Owner |
| To release to all ages, also: government ID if the owner is 18 or over, 2-step verification, and either 2 months in a row of Roblox Plus or Premium, or a refundable fee of 1,000 Robux for the game | [Create and publish][publish] | Not known | Choose the audience first (see [Decisions](#decisions-for-the-owner)) | Owner |
| To reach players under 16: 100 plays by very active, age-checked players of 16 and over within 60 days, and a safety review by Roblox | [Roblox Kids and Select][kids] | Not met | The plays can only come after a release to players of 16 and over. A paid quicker review costs 50,000 Robux | Owner |
| The same rules for every later update, not only the first release | [Create and publish][publish] | Not known | Keep the account checks and the ratings up to date | Owner |
| A place file under 100 MB | [Create and publish][publish] | Met. The built file, `build/Deepbelt.rbxl`, is 1.2 MB | Nothing | None |

### Content ratings

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Answer the whole Content Ratings Questionnaire truthfully. All ages needs it, with a rating of Minimal, Mild or Moderate. Wrong answers can lose the rating or bring moderation | [Content ratings][ratings], [Terms of Use][terms] 5.3.1 | Not met | Answer it. [Suggested answers](#answers-to-the-questionnaire) are below | Owner |
| Answer it again when an update changes any answer | [Content ratings][ratings] | Doesn't apply yet | Check the answers below in any pull request that adds a new kind of feature | Code and owner |
| In Australia, a game in Kids and Select needs an international (IARC) rating by 2 February 2027 | [Content ratings][ratings], [staff post, 10 November 2026][iarc] | Not met | The same questionnaire gives it. Accept the rating at the end | Owner |

### Random rewards and selling things

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Show the odds, and block the offer where it isn't allowed, for any random item bought with Robux or with something Robux can buy | [Paid random items][random], [staff post, 26 May 2026][randompost] | Doesn't apply. Nothing in `src` can be bought with Robux. Geodes, rare finds and event prizes are all earned by playing | Nothing, unless Robux purchases are added: see [If Robux purchases are ever added](#if-robux-purchases-are-ever-added) | None |
| No gambling a player can take part in, even pretend | [Content ratings][ratings] | Met. Nothing is staked. A Geode sells for $2 and the cheapest gem in one for $7 ([Items.luau:12](../src/shared/content/Items.luau#L12)), so opening one never loses value | Keep it so: no bets, wheels or slot machines, not even as decoration | Code |

### Checks for each player (`PolicyService`)

Roblox's `PolicyService` says what is allowed for each player, depending on their age and country. A game must ask it only before showing a feature it covers. The game never calls it, and that is right for everything it has today, apart from one unclear case.

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Check before showing ads, paid random items, trading of paid items, subscriptions, real goods for sale, sharing of pictures or clips, avatars made from photos, or an endless feed | [PolicyService][policy] | Doesn't apply. The game has none of them | Add the matching check in the same pull request as any such feature | Code |
| Check `IsEndlessContentAutoplayAllowed` before "media content (video or audio) that automatically and endlessly plays" | [PolicyService][policy] | Unclear. Music plays by itself, one track at a time with silences between ([Music.luau](../src/client/juice/Music.luau)). The rule seems meant for media feeds, but the words don't leave out music | Ask Roblox, or add the check so music waits for the player to turn it on where it isn't allowed | Owner, then code |
| Follow the rules for China in any game offered there | [PolicyService][policy] | Doesn't apply. The game isn't offered there | Look again if it ever is | Owner |

### Chat and text

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Filter any text a player types before others see it | [Text filtering][filter] | Doesn't apply. The game has no box to type in, and every text it shows is its own ([Strings.luau](../src/shared/content/Strings.luau)), apart from players' display names | Nothing. A box to type in, such as for naming a factory, would need the filter | Code |
| Show display names safely | [Text filtering][filter] | Unclear. Names are on plot signs, leaderboards and event notices ([LeaderboardService.luau:37](../src/server/play/LeaderboardService.luau#L37), [PlotService.luau:179](../src/server/world/PlotService.luau#L179)). No page read says a game must filter them | Nothing | None |
| Use Roblox's own chat for any chat between players | [Chat guidelines][chat] | Met. The place uses `TextChatService` ([default.project.json:89](../default.project.json#L89)) and the game adds no chat of its own | Nothing | None |
| Be ready for Roblox's new chat by May 2027 | [Staff post, 21 October 2026][chatpost] | Not checked. The game reads no messages, which is the main change, but it does move, resize and close the chat window ([CoreGui.luau:38](../src/client/ui/CoreGui.luau#L38)) | Set `TextChatService.PlatformIntegratedChat` to Enabled in Studio and see that the window still sits and closes where it should | Code |

### Players' data

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Delete everything stored about a player when Roblox passes on their request. A Roblox user ID counts as personal data | [RTBF and creators][rtbf] | Not met. Saves can be deleted, as each is filed under the player's ID ([ProfileSaves.luau:20](../src/server/save/ProfileSaves.luau#L20)), but nothing is set up to do it | Fill in the [two deletion templates](#deletion-templates) as soon as the game exists on Roblox, before anyone else plays | Owner |
| Read the message Roblox sends about these requests each day there are any. It comes even when deletion is automatic, and the creator stays responsible | [RTBF and creators][rtbf] | Not met | Decide who reads it. After each request, check that the save is gone within 30 days | Owner |
| The same for leaderboards that are saved | [Data store deletion][rtbfstore] | Doesn't apply. The leaderboards show only the players in the server, and nothing in them is saved ([LeaderboardService.luau:4](../src/server/play/LeaderboardService.luau#L4)) | A saved leaderboard would need a deletion template of its own | Code |
| Don't keep personal data forever without a reason | [RTBF and creators][rtbf] | Unclear. Saves are kept with no end date. No page read gives a period for players who stop playing | Decide how long to keep them | Owner |
| Don't send players' data to other services, and don't sell it, track players or build profiles of them | [Terms of Use][terms] 5.4, [staff post, 2 June 2026][privacypost] | Met. Web requests are off ([default.project.json:6](../default.project.json#L6)) and no code makes any. A save holds game progress and settings only ([SaveShape.luau](../src/server/save/SaveShape.luau)) | Nothing | None |
| Work with the new user IDs that differ from game to game | [Staff post, 10 June 2026][scoped] | Met for saves, which Roblox says need no change. Unclear for the faces on the leaderboards, which use the ID in a picture address ([Leaderboards.luau:92](../src/client/play/Leaderboards.luau#L92)) | Look at the leaderboard faces once the new IDs reach the game | Code |

### Ads, and asking for likes

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Register and label ads and sponsored content | [Advertising Standards][ads], [Ad integrations][adint] | Doesn't apply. The game has none | Nothing | None |
| Don't manipulate the like and dislike votes | [Terms of Use][terms] 5.1 | Met. The game never asks for a like, a favourite or a follow, and gives nothing for one | Keep it so. No page read names rewards for likes as allowed or banned, so the safe course is not to offer any | Code |
| No links to places outside Roblox, except in the page's Social Links | [Community Standards][standards], [Social media links][social] | Met. The game shows no links | If wanted, add Social Links on the page. The owner must be age-checked as 16 or over | Owner |

### Sounds, models and pictures

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Use only audio the game has permission for | [Audio assets][audio] | Met. All 71 sounds come from Roblox and two libraries it licenses, and the code allows no other source ([SoundAssets.luau:6](../src/shared/content/SoundAssets.luau#L6)) | Nothing | None |
| Uploaded pictures and meshes work in the released game | [Asset privacy][assets] | Met if the game belongs to the account that uploaded them. A game owned by a group would need permission for each restricted one, which can't be taken back | Choose who owns the game before it is uploaded | Owner |
| Uploaded pictures and meshes stay private | Our own rule. [Asset privacy][assets], [staff post, 5 May 2026][assetpost] | Not known. Roblox makes new pictures and meshes free for anyone to use unless the account's Asset Privacy setting is on. It starts on only for newer accounts, and an asset once open can't be closed again | Look at the setting and turn it on. Then look at a few of the uploaded files. Any that are open would have to be uploaded again | Owner |
| Uploads have passed moderation, or players can't see them | [Asset privacy][assets] | Not known. The upload script stops when an upload is refused ([cloud.mjs](../scripts/assets/cloud.mjs)), but nothing here shows a later decision | Open the uploaded game and look for missing models and icons | Owner |
| Don't use other people's names, art or brands | [Intellectual property][ip] | Not checked. "Deepbelt" is a working title, and the repo has no record of a search for the name | Search Roblox and the web for the name before choosing it for good | Owner |
| Say so if players can interact with an AI model in the game | [Generative AI][genai], [Terms of Use][terms] 3.6.1 | Doesn't apply. The game has none | Nothing. No rule was found that asks a creator to say how a game's models, pictures or code were made | None |

### The game's page

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| A square icon of at least 512 by 512, true to the game and fit for all ages | [Icons][icons] | Not met. The repo only has a small badge ([icon.svg](../assets/icon.svg)). Without one, Roblox makes a plain one | Make an icon, and upload it | Code, then owner |
| At least one thumbnail of our own, 16:9, best at 1920 by 1080. Since 19 October 2026, a game without one is never recommended on Roblox's home page | [Thumbnails][thumbs], [staff post, 19 October 2026][thumbpost] | Not met | Take up to five from the real game | Code, then owner |
| A true name and description, with no repeated or unrelated keywords | [Create and publish][publish], [Game descriptions][descriptions] | Not met. There is one line, `shortDescription` ([Strings.luau:6](../src/shared/content/Strings.luau#L6)) | Write the description: what the game is in the first sentence, no hashtags, under 1,000 characters | Code, then owner |
| A genre. It can change only once in 30 days | [Genres][genres] | Not met | Simulation, then Tycoon, fits best. Incremental Simulator is the other choice | Owner |

### Devices and accessibility

| Requirement | Source | State today | What is left | Who |
| --- | --- | --- | --- | --- |
| Turn the chat window off on consoles | [Console guidelines][console] | Not met. The window starts closed but can still be opened | A small code change, or leave consoles out at first | Code |
| On a console, reach everything with a controller, and keep it clear of the TV's edges | [Console guidelines][console] | Not checked. The controls are built, but nobody has held a controller ([Known issues](known-issues.md#not-tested)) | Play it with a real controller, on a real TV | Owner |
| Work on the devices the game is offered on | [Adaptive design][adaptive], which is advice | Not checked. Touch and phones have never been tried on a real device ([Known issues](known-issues.md#open)) | Play it on a phone, or offer only the devices that have been tried | Owner |
| Text that can be read, good contrast, and nothing told by colour or sound alone | [Accessibility][access], which is advice | Partly met. The game follows Roblox's reduced motion setting ([Comfort.luau:24](../src/client/state/Comfort.luau#L24)) and has its own volume and effects settings. It ignores the player's text size and transparency settings, and some text is small on a phone | Nothing is required. The text size setting would help most | Code |

## Every update

Once the game is out, servers from before an update keep running until everyone has left them ([Release game updates][updates]).

1. **See whether `VERSION` in [SaveShape.luau](../src/server/save/SaveShape.luau) went up** since the last release. A test makes sure it does when saves can hold something new ([An older server](design/runtime-architecture.md#54-an-older-server)).
2. **Publish the update.**
3. **If it went up, restart the old servers straight away.** They turn away anyone who has played the new version, and Roblox may send that player back to the same one. In Creator Hub, open the game, then **Configurations**, **Server management**. Choose the place, then **Restart Servers**, then **Restart only servers with outdated versions**, then **Restart**. Roblox used to call this "Restart servers for updates", and before that "Migrate to latest update".
4. **Leave out the delay, or keep it short.** With **Delay server restart** (1 to 60 minutes) the old servers take no new players from matchmaking, but keep turning away those who come by an invite or a friend's profile.

**What players see:** Roblox moves them to a server with the new version by itself, everyone in a server together. Their game is saved as they go, as when any server closes. An update that didn't raise `VERSION` can do without a restart.

## Answers to the questionnaire

What the game would answer today, going by the [Content ratings][ratings] page. The owner gives the real answers, and the form itself may word things differently.

| Question | Answer | Why |
| --- | --- | --- |
| Age-restricted content | No | There is nothing of the kind |
| Violence, blood, gore | No | There are no weapons, enemies or injuries. **Unclear:** Roblox means force "against players or NPCs", yet its examples include objects and walls, so read the form's wording with the pickaxe and the exploding seals in mind |
| Fear | No | **The owner's call:** Roblox lists "ominous music" as scary and "eerie audio" as horrifying. The game has a very quiet cave hum and, on layer 5, a soft "eerie wind" ([Soundscape.luau:54](../src/shared/content/Soundscape.luau#L54)). Listen to them before answering |
| Gambling | No | Nothing is staked, and no gambling is shown |
| Bad language, crude humour, drugs or alcohol, sexual content, dating | No | There is none in the game's texts |
| Digital purchases, paid random items | No | Nothing is for sale |
| Players can talk to each other | Yes | Roblox's own chat is on |
| Players can block, report, and chat is moderated | Yes | All three come with Roblox |
| Play can be limited to invited friends | No | It becomes Yes if private servers are turned on |
| Shares the player's real location | No | |
| Social hangout, private spaces | No | The game is about building |
| Free-form creation | No | Players put ready-made machines on a grid. Roblox's own example of free-form creation is a grid whose cells a player can mark, and it leaves out things put together from 3D models |
| Sensitive issues, content from other games, sharing pictures or clips, interacting with AI | No | |
| Feeds that load without end, or audio or video that plays automatically | Unclear | There is no feed, but music starts by itself. Ask Roblox, or answer Yes to be safe after finding out what a Yes limits |

## Deletion templates

Roblox can delete a player's save by itself if it is told where saves are. In Creator Hub, open the game, then **Configurations**, **Data stores manager**, **RTBF Deletion**, and add these two ([Data store deletion][rtbfstore]). Capital letters matter.

| Kind | Data store | Key | Scope | What it holds |
| --- | --- | --- | --- | --- |
| Key, standard | `Players` | `Player_{UserId}` | `global` | Every player's save ([Saves.luau:12](../src/server/save/Saves.luau#L12)) |
| Key, standard | `StudioPlayers` | `Player_{UserId}` | `global` | Saves from tests in Studio ([Saves.luau:13](../src/server/save/Saves.luau#L13)) |

A pull request that adds a data store, or changes these names, must change this table, and the owner must change the setting.

## If Robux purchases are ever added

The repo's rules already ban selling cash or luck, and gambling ([Contributor guide](../AGENTS.md#hard-rules)). Roblox's rules point the same way:

- **Selling cash or Sparks** would turn anything random they buy into a paid random item. So would selling better luck, or a better chance at a prize ([Paid random items][random], [staff post][randompost]).
- **Paid random items** need the odds of every result shown as percentages before buying, a `PolicyService` check for each player, and a Yes in the questionnaire.
- **Fixed things with no chance in them,** such as a colour for the player's belts, stay clear of all that. The questionnaire's answer about digital purchases would still become Yes.
- **Rewards for watching an ad** may not be random.

## Decisions for the owner

1. **Whether to publish at all, and when.** Uploading the game for the owner alone, with nobody else able to open it, would already let saving between visits be tested.
2. **Who can play:** players of 16 and over only, which is the quick way, or all ages. All ages fits the game best, but takes ID, more steps, and 100 plays by older players first.
3. **The fee or a subscription,** for all ages: 1,000 Robux, refundable, or two months in a row of Roblox Plus or Premium.
4. **Who owns the game:** the personal account that uploaded the models, or a group. The models and icons work in that account's own games with nothing more to do; a group's game needs permission for the restricted ones.
5. **Which devices:** the advice here is to start with computers, then add phones and consoles once each has been tried.
6. **The name, icon, thumbnails, description and genre.**
7. **Whether Roblox may use the game to train its AI.** A switch in the publish window decides, and it starts **on** ([AI data sharing][aidata]). For a private project the advice here is to turn it off, first in Creator Hub's settings and then again when publishing.
8. **Private servers:** on or off. On changes one answer in the questionnaire.
9. **How long to keep the saves of players who stop playing.**
10. **Who watches the game once it is out:** reads Roblox's messages, answers deletion requests and reports rule-breaking. The [Terms of Use][terms] (5.3) make the creator responsible.
11. **Whether anything will ever be sold for Robux.**

## Where Roblox's pages were unclear

- **The 1,000 Robux refund:** one page says it is paid back if the game keeps 25 very active players for 60 days ([Create and publish][publish]). Another says after 90 days either way ([Kids and Select][kids]).
- **Music that starts by itself:** no page says whether background music counts as autoplay.
- **Asking for likes and favourites:** no page read names it. Players' forum posts say different things and aren't rules.
- **How a game was made:** no rule was found about saying that AI tools were used to make models, pictures or code.
- **Which devices a game is offered on:** players' forum posts say the switch is in Creator Hub, but no current Roblox page was found that shows where.
- **Help pages:** Roblox's help site refuses automatic reading, so the Terms of Use and the Advertising Standards were read as dated copies in a public web archive. Read the live pages before relying on them.

## Sources

All read on 23 December 2026. Every Creator Hub page (addresses starting `create.roblox.com`) says it was last updated on 18 December 2026, except the two marked, which show no date.

| Page | Where it was used |
| --- | --- |
| [Create and publish games and places][publish] | Releasing, the page, fees |
| [Roblox Kids and Select][kids] | Ages |
| [Content ratings][ratings] | The questionnaire |
| [Paid random items policy guidelines][random] | Random rewards |
| [PolicyService][policy] (no date shown) | Checks for each player |
| [Text filtering][filter], [Chat system guidelines][chat] | Text |
| [RTBF and creators][rtbf], [Data store right to be forgotten][rtbfstore] | Deleting data |
| [Users][users] (no date shown) | The new user IDs |
| [Ad integrations][adint], [Social media links][social] | Ads and links |
| [Release game updates][updates] | Every update |
| [Asset privacy][assets], [Audio assets][audio], [Intellectual Property Guidelines][ip] | Sounds, models and pictures |
| [Games with Generative AI][genai], [AI data sharing][aidata] | AI |
| [Icons][icons], [Thumbnails][thumbs], [Game descriptions][descriptions], [Genres][genres] | The game's page |
| [Console development guidelines][console], [Adaptive design guidelines][adaptive], [Accessibility guidelines][access] | Devices |
| [Community Standards][standards] | Links, honest pages |
| [Roblox Terms of Use][terms] | In force from 1 November 2026. Archive copy of 21 December 2026 |
| [Advertising Standards][ads] | Updated 9 October 2026. Archive copy of 4 December 2026 |
| [Clarifying Requirements for Paid Random Items][randompost] | Staff post, 26 May 2026 |
| [A Reminder About User Privacy and Third-Party Integrations][privacypost] | Staff post, 2 June 2026 |
| [Privacy for Newly-Created Image, Mesh, and Decal Assets][assetpost] | Staff post, 5 May 2026 |
| [Introducing Scoped User Identifiers][scoped] | Staff post, 10 June 2026, updated 1 September. Planned for October 2026; not seen as finished |
| [Homepage Recommendation Eligibility Now Requires a Custom Thumbnail][thumbpost] | Staff post, 19 October 2026 |
| [Important TextChatService Updates][chatpost] | Staff post, 21 October 2026, updated 28 October |
| [Introducing IARC Age Ratings in Australia][iarc] | Staff post, 10 November 2026, updated 17 December |

[publish]: https://create.roblox.com/docs/production/publishing/publish-games-and-places
[updates]: https://create.roblox.com/docs/projects/update-games
[kids]: https://create.roblox.com/docs/production/publishing/kids-and-select
[ratings]: https://create.roblox.com/docs/production/promotion/content-ratings
[random]: https://create.roblox.com/docs/production/monetization/paid-random-items
[policy]: https://create.roblox.com/docs/reference/engine/classes/PolicyService
[filter]: https://create.roblox.com/docs/ui/text-filtering
[chat]: https://create.roblox.com/docs/chat/guidelines
[rtbf]: https://create.roblox.com/docs/production/publishing/RTBF-and-creators
[rtbfstore]: https://create.roblox.com/docs/cloud-services/data-stores/right-to-be-forgotten
[users]: https://create.roblox.com/docs/players/users
[adint]: https://create.roblox.com/docs/production/promotion/ad-integrations
[social]: https://create.roblox.com/docs/production/promotion/social-media-links
[assets]: https://create.roblox.com/docs/projects/assets/privacy
[audio]: https://create.roblox.com/docs/audio/assets
[ip]: https://create.roblox.com/docs/production/publishing/ip-guidelines
[genai]: https://create.roblox.com/docs/generative-AI
[aidata]: https://create.roblox.com/docs/ai-data-sharing
[icons]: https://create.roblox.com/docs/production/publishing/experience-icons
[thumbs]: https://create.roblox.com/docs/production/publishing/thumbnails
[descriptions]: https://create.roblox.com/docs/production/publishing/descriptions
[genres]: https://create.roblox.com/docs/production/publishing/experience-genres
[console]: https://create.roblox.com/docs/production/publishing/console-guidelines
[adaptive]: https://create.roblox.com/docs/production/publishing/adaptive-design
[access]: https://create.roblox.com/docs/production/publishing/accessibility
[standards]: https://about.roblox.com/community-standards
[terms]: https://en.help.roblox.com/hc/en-us/articles/115004647846-Roblox-Terms-of-Use
[ads]: https://en.help.roblox.com/hc/en-us/articles/13722260778260
[randompost]: https://devforum.roblox.com/t/clarifying-requirements-for-paid-random-items/4654622
[privacypost]: https://devforum.roblox.com/t/a-reminder-about-user-privacy-and-third-party-integrations/4665118
[assetpost]: https://devforum.roblox.com/t/full-release-privacy-for-newly-created-image-mesh-and-decal-assets/4620416
[scoped]: https://devforum.roblox.com/t/update-on-safety-privacy-introducing-scoped-user-identifiers/4677155
[thumbpost]: https://devforum.roblox.com/t/homepage-recommendation-eligibility-now-requires-a-custom-thumbnail/4945086
[chatpost]: https://devforum.roblox.com/t/4948433
[iarc]: https://devforum.roblox.com/t/introducing-iarc-age-ratings-in-australia/4985897
