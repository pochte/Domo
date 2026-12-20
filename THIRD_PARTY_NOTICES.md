# Domo — Third-Party Acknowledgements & Credits
Domo is an addon for Windower 4, developed and maintained by **pochte**.
During development, I used code, assets, examples and ideas from other Final Fantasy XI addons and community projects. Domo grew with the help of these projects and the work of their original developers.
This page acknowledges the developers and projects that contributed to Domo's development. Domo would not be the same without them.
---
## 1. Shopper
**Original Author:** Sammeh of Quetzalcoatl  
**Copyright:** © 2017, Sammeh
**Original Project:**  
https://github.com/SammehFFXI/FFXIAddons/tree/master/Shopper
**Licence:** BSD 3-Clause (full text under "Licence Texts" below)
**Contribution to Domo:**
- Shopper's original implementation provided the foundation and inspiration for Domo's shopping functionality.
- Its purchasing workflow influenced Domo's approach to NPC interaction, shop inventory handling and automated purchasing.
- Domo's original buying implementation was subsequently rewritten and expanded into its own more comprehensive system.
- BuyLogic follows elements of Shopper's purchasing approach:
  - Initiating NPC interaction through an outgoing `0x01A` packet (Category 0).
  - Waiting for the incoming `0x03C` shop item list.
  - Identifying the requested item's shop slot.
  - Sending an outgoing `0x083` purchase packet containing the requested count and shop slot.
  - Blocking incoming `0x03E` and `0x036` packets while purchasing to prevent the shop window and NPC dialogue from appearing.
  - Skipping purchases when inventory space is unavailable.
- BuyLogic was independently written, with its own packet parsing, inventory calculations, currency handling, saved NPC lookup, multi-packet shop list handling, cancellation, zone-change cancellation and other functionality.
- Shopper's original `buyall` loop, `find` command, item lookup and hardcoded menu packet implementation were not incorporated.
**Attribution and Licensing:**
Shopper remains the original work of Sammeh. All applicable original copyright notices, licence conditions and disclaimers are retained in accordance with its original licence.
Credit is given to Sammeh for the original work and ideas that helped establish Domo's shopping functionality.
---
## 2. QuickTrade
**Original Gist Publisher:** SvenBent
**Original Addon Author:** Valok@Asura  
**Original Update Credit:** Daneblood@Phoenix
**Original Project:**  
https://gist.github.com/SvenBent/8f516e5c992f7fdbc975a435a2a85899
**Licence:** The Unlicense (public domain dedication)
**Contribution to Domo:**
- The original QuickTrade code provided the foundation for Domo's Trash, Sell and Trade functionality.
**Attribution and Licensing:**
QuickTrade was released as free and unencumbered software into the public domain under the Unlicense.
Credit is given to SvenBent for publishing the original Gist, and to Valok@Asura and Daneblood@Phoenix for the authorship and development credits identified in the original addon.
Original authorship is acknowledged in recognition of the work that provided the foundation for these Domo systems.
---
## 3. XivParty
**Original Author:** Tylas11
**Original Project:**  
https://github.com/Tylas11/XivParty
**Contribution to Domo:**
- Only XivParty's background image assets are reused within Domo.
- These background assets are integrated into Domo's own interface.
- Domo implements its own UI toggle for selecting skins, rather than relying on XivParty's original command-based system.
- No XivParty source code or functionality was incorporated.
**Attribution and Licensing:**
Credit is given to Tylas11 for the original background assets. Domo's skin integration and UI toggle were independently implemented by pochte.
The visual elements include FFXI-style UI gradients and imagery. No claim of ownership is made over Square Enix's original game assets.
---
## 4. GearSwap
**Original Author / Maintainer:** Selindrile
**Original Project:**  
https://github.com/Selindrile/GearSwap
**Contribution to Domo:**
- GearSwap itself is not used, and no GearSwap code or files are included in Domo.
- Selindrile's GearSwap logic inspired parts of Domo's independently developed implementations, including:
  - Some Summoner spell and ability handling.
  - Warp item (Go Home) handling.
  - Automatic Utsusemi.
  - Automatic weapon skills.
  - Food handling.
**Attribution:**
This acknowledgement recognises inspiration only. Credit is given to Selindrile for the GearSwap work that influenced these Domo systems.
Domo's implementations were independently developed for Domo. No GearSwap source code or assets are redistributed.
---
## 5. TrustSupport
**Original Author / Maintainer:** MogSafe
**Original Project:**  
https://github.com/MogSafe/TrustSupport
**Contribution to Domo:**
- Inspired the concept of an in-game visual interface for managing and selecting Trust party compositions.
- Influenced the idea of making Trust selection and party management accessible through Domo's UI.
**Attribution:**
I thank MogSafe and the TrustSupport project for the interface concept that helped inspire Domo's Trust management features.
Domo uses its own preferred Trust selection, party management, summoning and recovery systems, developed independently.
No source code or assets from TrustSupport are used in Domo.
---
## 6. Lazy
**Original Author:** tdk1069
**Original Project:**  
https://github.com/tdk1069/Lazy
**Contribution to Domo:**
- Only the skill list from Lazy was used. It provided the original skill database that Domo's skill system is built upon.
- Domo uses a modified and expanded version of the original skill list, incorporating additional skills introduced since Lazy's original implementation.
- Lazy was also the project from which Domo originally began. What started as a relatively simple automation project gradually evolved into a much larger, independent addon with its own features, systems and interface.
**Attribution:**
The upstream origins of Lazy's skill list are not known to the Domo author. Credit is therefore given to tdk1069 for the Lazy project, while acknowledging that the original skill data may include contributions from earlier authors.
Special thanks to tdk1069 for the original skill database and, more importantly, for the project that served as the starting point and inspiration for Domo.
Of all the projects acknowledged here, Lazy holds a particularly significant place in Domo's development. Its original work helped lay the foundation for what Domo has since become.
---
## 7. Skillchains
**Original Author:** Ivaar  
**Copyright:** © 2017, Ivaar
**Original Project:**  
https://github.com/Ivaar/Skillchains
**Licence:** BSD 3-Clause (full text under "Licence Texts" below)
**Contribution to Domo:**
- Provided the skillchain monitoring logic that formed the basis of Domo's own skillchain monitoring system.
- Inspired the development of Domo's Magic Burst monitoring functionality.
- Helped shape the design of Domo's Magic Burst automation.
- `Logic/Combat/skillchain.lua` contains the ported Skillchains implementation.
- `Logic/Combat/skills.lua` contains Ivaar's original skill and skillchain property data and retains its original copyright and BSD licence header.
**Attribution:**
Credit is given to Ivaar for the original Skillchains project and the work that inspired Domo's skillchain and Magic Burst systems.
---
## 8. RollTracker
**Original Project:** Windower RollTracker
**Original Documentation:**  
https://docs.windower.net/addons/rolltracker/
**Original Author:** Balloon
**Contribution to Domo:**
- Domo's roll detection and logging (`Logic/Jobs/cor_logic.lua`) is ported from RollTracker, including its table of lucky and unlucky roll numbers.
- Uses the tracked roll information to help determine which abilities and actions Corsair should perform.
- Roll information serves as an input into Domo's Corsair job logic and ability automation.
**Attribution:**
Credit is given to Balloon and the Windower RollTracker addon for the roll-tracking logic and data that support Domo's Corsair automation.
Any directly incorporated source code retains its applicable original copyright notices and licence conditions.
---
## 9. Voidwalker Tracking
**Original Author:** Garyfromwork of Asura  
**Copyright:** © 2020, Garyfromwork
**Original Project:**  
https://github.com/garyfromwork/VoidWalker
**Contribution to Domo:**
- Original Voidwalker tracking and distance-detection implementation.
- Reference for directional tracking and navigation.
- Adapted and integrated into Domo as Voidwalker Mode (`Logic/Jobs/VoidwalkerLogic.lua`).
- The original copyright and licence header is retained in the adapted implementation.
**Attribution and Licensing:**
Special thanks to Garyfromwork for creating the original VoidWalker addon and personally granting permission for its code to be adapted and integrated into Domo.
The original work remains credited to Garyfromwork. Modifications and Domo-specific integration are the work of pochte.
The original licence header is retained, including its references to DistancePlus and Sammeh. See Section 11 for further acknowledgement of that reference.
---
## 10. TradeNPC
**Original Author:** Ivaar  
**Copyright:** © 2018, Ivaar
**Original Project:**  
https://github.com/Ivaar/Windower-addons/blob/master/TradeNPC/TradeNPC.lua
**Licence:** BSD 3-Clause (full text under "Licence Texts" below)
**Contribution to Domo:**
- Provided the foundational trade implementation used by Domo's NPC trading functionality.
- Domo's `CleanupLogic.lua` is based on TradeNPC's original trade logic, adapted into a looping and cancellable system.
- The original implementation provided the foundation for trade packet construction, including the `C4I11C10HI` packet format, eight-slot trade construction, item resource lookups and inventory slot searches.
- TradeNPC's NPC validation logic also provided the basis for Domo's existing trade target validation.
- Domo's current Go/Stop button integration adds two small wrapper functions, `Cleanup_Trade_Running` and `Cleanup_Trade_Toggle`. These were independently added by pochte. The original trade packet construction and trade loop remain unchanged.
**Attribution and Licensing:**
Credit is given to Ivaar for the original TradeNPC implementation and the trade functionality that became part of Domo.
TradeNPC's original source code has been adapted for Domo. Applicable original copyright notices, licence conditions and disclaimers are retained in accordance with its original BSD licence.
Domo's additional looping, cancellation and integration functionality are modifications developed by pochte.
**Additional Clarification:**
TradeNPC's contribution is limited to Domo's trade functionality. Domo's `BuyLogic.lua` does not contain TradeNPC code.
The NPC validation condition used by BuyLogic overlaps with TradeNPC's original target validation. This condition was inherited from Domo's existing `Trade_Valid_Target` implementation, which already originated from TradeNPC.
No additional TradeNPC implementation was incorporated into BuyLogic.
---
## 11. DistancePlus
**Original Author:** Sammeh (as identified by the original VoidWalker licence header)
**Original Project:** Original project location not independently confirmed.
**Contribution to Domo:**
- DistancePlus is not directly used in Domo.
- The VoidWalker addon (Section 9) carries a licence header referencing DistancePlus and Sammeh.
- This suggests a possible upstream connection between DistancePlus and VoidWalker.
- As Domo's Voidwalker Mode is adapted from VoidWalker, this possible upstream connection is acknowledged here.
**Attribution and Licensing:**
The original VoidWalker licence header is retained in `Logic/Jobs/VoidwalkerLogic.lua` and reproduced under "Licence Texts" below.
This acknowledgement recognises the reference in the original licence header. It does not claim that DistancePlus source code was independently incorporated into Domo.
---
## 12. Superwarp
**Original Project:** Superwarp (separate Windower addon)
**Contribution to Domo:**
- Domo's Settings and Utility buttons for Home Points and Sortie warps send commands to the Superwarp addon, which the user installs separately.
- No Superwarp source code is included in Domo.
**Attribution:**
Credit is given to the Superwarp developers for the addon these buttons control.
---
## 13. Windower
**Original Project:** Windower 4
**Contribution to Domo:**
- Domo runs on Windower's Lua API and uses its bundled libraries, including packets, resources, extdata and texts.
- Windower's published packet field definitions are used as references for Domo's packet handling, including shop, trade and NPC menu interactions.
- No Windower source code is redistributed with Domo.
**Attribution:**
Credit is given to the Windower team and the contributors who developed and documented the framework, libraries and game's packet definitions.
---
## 14. RemFarm (Rem's Tale Farming)
**Original Author:** Kiri
**Contribution to Domo:**
- Kiri provided the original base code for Domo's Rem's Tale farming automation, including the Lua logic, routes and menu data.
- This was shared directly with the Domo author for use in Domo, with credit requested as "Kiri".
- The code was integrated into Domo as `Logic/ZoneLogic/Bcnm/RemFarm.lua`, with supporting `routes.lua`, `menus.lua` and `config.lua`.
- Domo's integration was developed by pochte, including the Superwarp hooks and UI buttons.
**Attribution:**
Credit is given to Kiri for the original Rem's Tale farming automation that became Domo's RemFarm system.
Modifications, fixes and Domo-specific integration are the work of pochte.
---
# Licence Texts
The following original licence notices are reproduced for the applicable third-party source code incorporated into Domo. Each applies only to the work named above it.
### Shopper — Copyright © 2017, Sammeh of Quetzalcoatl
```text
All rights reserved.
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:
    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above copyright
      notice, this list of conditions and the following disclaimer in the
      documentation and/or other materials provided with the distribution.
    * Neither the name of Shopper nor the
      names of its contributors may be used to endorse or promote products
      derived from this software without specific prior written permission.
THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL Sammeh BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
### TradeNPC — Copyright © 2018, Ivaar
```text
All rights reserved.
Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:
* Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
* Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
* Neither the name of TradeNPC nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.
THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL IVAAR BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
### SkillChains — Copyright © 2017, Ivaar
```text
All rights reserved.
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:
* Redistributions of source code must retain the above copyright
  notice, this list of conditions and the following disclaimer.
* Redistributions in binary form must reproduce the above copyright
  notice, this list of conditions and the following disclaimer in the
  documentation and/or other materials provided with the distribution.
* Neither the name of SkillChains nor the
  names of its contributors may be used to endorse or promote products
  derived from this software without specific prior written permission.
THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL IVAAR BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
### VoidWalker — Copyright © 2020, Garyfromwork of Asura
Reproduced from the original source, including its references to DistancePlus and Sammeh.
```text
All rights reserved.
Updated: 04/27/2026
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:
* Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
* Redistributions in binary form must reproduce the above copyright
notice, this list of conditions and the following disclaimer in the
documentation and/or other materials provided with the distribution.
* Neither the name of DistancePlus nor the
names of its contributors may be used to endorse or promote products
derived from this software without specific prior written permission.
THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL Sammeh BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
### QuickTrade — The Unlicense
The following is the public-domain dedication and disclaimer included in the original QuickTrade source.
```text
This is free and unencumbered software released into the public domain.
Anyone is free to copy, modify, publish, use, compile, sell, or
distribute this software, either in source code form or as a compiled
binary, for any purpose, commercial or non-commercial, and by any
means.
In jurisdictions that recognize copyright laws, the author or authors
of this software dedicate any and all copyright interest in the
software to the public domain. We make this dedication for the benefit
of the public at large and to the detriment of our heirs and
successors. We intend this dedication to be an overt act of
relinquishment in perpetuity of all present and future rights to this
software under copyright law.
THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.
For more information, please refer to http://unlicense.org/
```
---
# AI-Assisted Development
AI tools were used throughout Domo's development as supplementary development, testing and organisational assistance.
Their use included:
- Lua syntax checking and identifying potential errors.
- Assisting with bug investigation and fixes.
- Supporting testing and troubleshooting within a sandboxed environment.
- Helping maintain and organise project documentation.
- Tracking implemented features and helping keep the README accurate.
- Helping review, clarify and organise features as the project grew in scope and complexity.
- Assisting with adding and refining code comments to improve readability and clarify functionality.
AI assistance was used as a development aid, not as a replacement for project ownership or development direction.
**Domo's design decisions, feature requirements, architecture, integration and overall development direction remain the responsibility of pochte.**
---
# Acknowledgements
Domo is a project created to simplify and bring together many in-game systems into one convenient interface.
While it contains numerous utility functions, Domo is also, in essence, an automation tool. Certain functions should therefore be used with caution. The developer accepts no responsibility for misuse of the addon or its source code.
Domo stands on the shoulders of the Final Fantasy XI and Windower addon development community.
The developers and projects listed above retain ownership and authorship of their respective original work. Their inclusion in this acknowledgement does not imply any affiliation with, endorsement of or support for Domo.
Domo is independently maintained by **pochte**.
Thank you to all the developers who have shared their work with the community. Their generosity and openness have made it possible for others to learn from, build upon and improve their contributions.