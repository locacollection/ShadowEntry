# Directional locomotion evidence

The existing forward-walk and idle candidates are not a replacement for actual directional motion. The free Quaternius Standard 2 inventory lacked dedicated sideways and backward walks.

New source: **The 100STYLE Dataset - Ian Mason**, CC BY 4.0.
- Original: https://www.ianxmason.com/100style/
- License: https://creativecommons.org/licenses/by/4.0/
- Conversion: CodePawl glTF conversion (Quaternius Universal Base Characters, CC0-1.0); revision-pinned mirror rxr1/100style-glb.
- Revision: 2afae61ddd67cdf2d6476beb49128b2044752801
- Paper: Mason, Starke and Komura (2022), DOI 10.1145/3522618.

Intake is limited to three neutral recordings: Neutral_FW, Neutral_BW and Neutral_SW. The converted clips have been trimmed from the original mocap by the converter. The pipeline records SHA256 and byte count from immutable repository LFS metadata and compares each downloaded file. No mesh or recording is a production asset. If derivative motions are eventually shipped, preserve the creator credit, license, source link and record of conversion and further changes in game credits and asset registry.

The Blender analyzer examines root trajectory against hip-relative axes, calibrates forward using the forward recording, and identifies relatively stable candidate windows with limited turning and low-moving foot samples. A window is NOT a loop or foot-contact approval. Left and right must be independently measured; absent directions are not declared available. Subsequent work must pin measured digests, choose loop boundaries, remove root travel, retarget to our dressed rig, check foot contact and native rendering, and preserve attribution. No mirroring or diagonal synthesis is approved here.

## Source cycle extraction

PR #223 measured all four cardinal directions, with both lateral directions coming from actual Neutral_SW samples. The three recording digests are now locked to those verified by CI.

The extractor searches around measured windows for 24–64 frame cycles at 30 Hz. It compares original endpoint toe positions and velocities, skeletal rotation continuity, actual root travel direction and heading change. It also requires low-height low-velocity contact candidates and measurable lift for both toes. Only a candidate meeting every threshold is exported. Blocked directions remain explicit in the report; the pipeline does not fabricate a missing cycle, force equal endpoint poses or mirror an opposite direction.

A constant yaw normalization brings the measured average heading to the source rest heading. Horizontal root translation is removed from each frame while preserving vertical motion and local articulation. The exported GLB contains animation and hierarchy only, not the source character or texture assets. A separate re-read verifies its root drift and motion data. The original recorded seam is retained, not hidden by blending. These are source-stage candidates, not dressed-rig or visual approval.

Next gate: retarget only measured cycle candidates onto the existing 53-bone dressed operator, verify glTF structure and Godot playback, repeat native seam and foot metrics, and review at gameplay zoom. Diagonal motion remains a separate requirement.

## Dressed-rig directional retarget review

PR #224 produced four cycle candidates (forward 43 frames, backward 38, left 38, right 39). Source-stage toe seams were 0.087, 0.044, 0.050 and 0.031 m respectively. These numbers are not native shoe contact results.

The existing retarget solver now supports an explicit 100STYLE mode without replacing the baseline CC0 animations. It retains bounded lateral pelvis sway as well as vertical displacement, applies semantic joint and segment alignment, and produces a separate directional review directory. The review carries recording and cycle hashes, original frame ranges, license/credit, source speeds and expected native direction. All four must import into Godot on the same dressed 53-bone rest skeleton, without root drift or animated scale. Native foot traces are compared against source/bake traces; estimated planted-foot travel must point within 30 degrees of its intended cardinal axis and stay near scaled measured source speed. Failed candidates are classified as blocked, not used by the preview.

No directional asset is registered for production or shipped by this change. Native measurements and subsequent gameplay-scale visual review are separate gates; diagonal locomotion is not yet qualified.

## Contact consistency correction

PR #225 rendered all four retargets and passed the structural native checks. Only forward qualified for calibration; backward, left and right were blocked exclusively by inconsistent low-toe contact velocity. Their measured residuals were 0.2171, 0.1701 and 0.1808 m/s, respectively.

The next bake fits a bounded periodic horizontal pelvis offset against the existing low-toe contact samples. The correction is limited to 0.065 m total displacement and 0.018 m per 30 Hz frame, has zero mean and identical endpoint offsets, and cannot change vertical motion, bone rotations or original loop seam. Candidate corrections are scored against direction, scaled recording speed and contact residual; clean input is left unchanged. Actual Blender poses are remeasured after keyframe changes and compared to the expected translation. The original quality thresholds are retained, and Godot metrics are compared to the PR #225 native baseline.

Low toe height is only a contact hypothesis, not proof of a planted shoe. This is a calibration correction, not an IK-based foot lock or visual approval. If a direction still fails its gate, it remains blocked.

## Independent leg IK correction

PR #226 passed all four workflows but applied no shared pelvis corrections, and the three rejected native residuals remained unchanged. The new offline experiment fits independent periodic offsets for each ankle. The maximum offset and per-frame change remain 0.065 m and 0.018 m. A two-segment geometric solve preserves thigh and shin lengths and the authored bend plane, retains the original world foot rotation and vertical toe position, and rejects unreachable or excessive rotations. Whole-cycle trials are evaluated on actual Blender bone positions before committing any keyframe; a rejected trial leaves the prior animation intact. Native Godot playback and the unchanged numerical thresholds still decide calibration eligibility. This is not a runtime foot-locking system or production approval.

## Interactive directional review

PR #227 passed all four workflows; actual native contact residuals for backward, left and right improved to 0.1818, 0.1307 and 0.1461 m/s. All four now qualify for calibration, not production approval.

The developer preview stages only verified calibrated mocap candidates and resolves walking direction relative to the operator's facing using actual rig anatomical axes. Movement cadence uses measured projected contact speed, and pose playback follows traveled distance. Existing fixed-facing and look-at-point commands retain their facing independently of translation. Nearest-cardinal selection is an explicit temporary approximation for diagonal travel; genuine diagonal motion/blending remains a future qualification requirement. Preview smoke checks a four-direction closed route at fixed facing, plus the existing camera, route, pause and waypoint actions. Desktop CI is not device or visual approval.

## Continuous diagonal blend

PR #228 passed both workflows and the furnished preview exercised all four cardinal gaits. Nearest-cardinal selection is replaced with a two-source quaternion/position blend between adjacent measured rig axes. Weights are proportional to local movement components divided by measured projected cardinal speeds, so the weighted velocity points along the requested route. One normalized distance-driven gait phase persists across moving directions, using weighted stride length and per-clip phase offsets derived by comparing bilateral native toe-height profiles to the forward reference. The phase RMSE is recorded; profile matching is not proof of synchronized planted contacts. Stop/start still use the existing pose crossfade. Native smoke now includes all four cardinal and four diagonal combinations. Diagonal blends are interpolations, not dedicated mocap recordings; blended foot contact, gameplay-scale visual quality and device performance remain unapproved.

## Eight-direction blended contact review

PR #229 passed three workflows, including all eight directional combinations in the furnished preview. Measured phase alignment errors for backward, left and right were 0.2575, 0.2422 and 0.2003 normalized-profile RMSE. The new review samples the actual equipped target skeleton at 60 Hz for a complete cycle in each cardinal and diagonal direction. It measures toe height, lift, seam, per-frame discontinuity and low-toe world velocity by adding the planned constant body displacement to the displayed actor-local foot trajectory. The original contact thresholds are retained, but the world-slip comparison uses the requested velocity rather than a fitted velocity median. It is consequently a stricter distinct diagnostic. The review includes four cardinal controls and reports every blocked direction explicitly. It does not silently reinterpret a blocked blend as approved and does not measure collision geometry or actual shoe mesh contact. Final visual, dynamic turning, pause/resume and device approval remain separate.

## World-relative contact correction

PR #230 passed both workflows but the stricter requested-world-velocity review blocked seven directions. Forward passed with 0.1643 m/s median slip at its calibrated speed. Backward had 0.3141 m/s; lateral and diagonal directions had 0.1533–0.1941 m/s. Two diagonals also had toe ground penetration. This is distinct from earlier fitted-velocity calibration.

The new native review fits periodic per-foot horizontal offsets against the *actual requested displacement*, not a fitted median direction. It limits displacement to 0.065 m and change per 60 Hz sample to 0.009 m, retains equal endpoint offsets and tests bounded smoothing/regularization. A separate constant pelvis lift up to 0.04 m addresses blend-induced penetration. For each trial the original complete pose is restored, and a native two-segment leg solve preserves segment lengths and foot orientation with 25/30 degree thigh/calf limits. Actual foot and toe positions must match the proposed correction to within 0.003 m. Whole-cycle trials are scored by the unchanged world-relative classifier; a new failure reason rejects the trial. Raw and best measured candidate reports remain separate. Passing controls are untouched. This is review-only: the pose is restored and no correction table or gameplay behavior is promoted. Dynamic turning/contact transitions and actual shoe-surface contact remain unverified.

## Locally constrained contact and stride calibration

PR #231 passed both workflows. All seven blocked directions improved, with four of eight directions qualifying under the stricter world-relative gate. The corrected forward-positive-X, back-negative-X and forward-negative-X diagonal candidates measured 0.1300, 0.1288 and 0.1222 m/s respectively. Ground penetration reasons cleared. Remaining slip: positive X 0.1719, back-positive-X 0.1895, backward 0.3104, negative X 0.1764 m/s.

The previous periodic least-squares solver uses a common scale when any offset or edge violates its limit, which can unnecessarily reduce useful corrections elsewhere. Retain those trials as controls and add cyclic local projection, with an optional robust residual loss for isolated discontinuities. Both fit variants preserve the existing 0.065 m displacement and 0.009 m per-sample bounds, mean centering and equal endpoint offsets. For blocked results only, test calibrated stride multipliers 0.85–1.15 with identical sampled gait phase and adjusted constant body displacement. Candidate ranking is predictive only; actual native two-leg IK and the unchanged world-contact classifier determine acceptance. A candidate cannot gain a passing status solely through increased relative tolerance at a faster speed. Passing prior trials are preserved. Record the selected stride multiplier and solver method for reproducibility.

This remains an offline/review-only experiment. A changed stride is not yet an applied runtime speed or a validated dynamic movement correction. No asset approval, gameplay promotion or mobile performance claim.

## Native review coverage and tactical pause

PR #232 merged with a passing production-foundation workflow; the equipped native review did not run because its path filters omitted game/presentation. Its constrained contact/stride results are therefore not verified. Add presentation and relevant regression test paths to the native workflow and publish all eight measured baseline/corrected results in its step summary. Retain candidate-only classification and the existing no-APK default.

Separately, manual tactical pause and initial planning now hold the displayed skeleton, gait phase, animation selection and facing for both operators, including the inactive operator. Paused route rebasing must not restart the moving gait. The equipped preview smoke captures both complete poses and verifies they remain identical across the paused edit interval before resuming. Automatic route completion retains the existing idle-settling behavior. No production approval or device-performance claim.

## Independent backward source reselection

PR #233 ran the previously missing full native review, and both workflows passed. Six of eight directions passed world-relative calibration after corrections; backward-positive-X remained at 0.150233 m/s and backward at 0.262205 m/s. Tactical pose hold passed for both operators.

Rather than continue fitting the same backward cycle, search the pinned Neutral_BW recording across independent time windows, rank source-world contact error against the intended backward axis, retain the established unmodified seam and source-motion gates, and extract up to four independent alternatives. Retarget them in an isolated review directory, validate GLBs and native playback, then measure original and each eligible alternative in pure backward and both backward diagonal blends with the unchanged native contact correction and quality gates. Native comparison uses the dressed target rig, not an actual shoe-mesh contact simulation or full furnished scene. No candidate replaces the existing four clips, and no runtime corrections or asset approval are promoted by this review.

## Selected backward preview and replayable contact profiles

PR #234 passed all four workflows. Four alternative genuine cycles each passed three-direction corrected review. Alternative 1 (Neutral_BW frames 3075–3112) had the lowest combined corrected error across straight backward and both diagonals: 0.154476, 0.122748 and 0.126704 m/s. The preview now loads only this verified alternative under its existing semantic walk_back key, without renaming source files or changing the production catalog. The original backward candidate is retained in research.

The equipped preview now requires eight passing corrected directions and exports periodic, bounded per-foot offsets, pelvis lift, stride multiplier and source hashes. Every profile is JSON-round-tripped, validated, and replayed independently on both equipped skeletons; each replay must pass the unchanged contact classifier and reproduce the measured median error within 0.003 m/s. The native build checks the serialized profile contract independently. These are candidate profiles for constant direction and phase only, not yet applied to live routes. Arbitrary-angle interpolation, dynamic turning and contact transitions, visual review and Android performance remain separate gates.

## Live candidate contact playback

PR #235 passed both workflows: eight corrected directions, sixteen passing independent rig replays and the serialized profile contract. The measured straight backward error is 0.15448 m/s; all eight corrected profiles meet the existing direction-specific contact gate.

The preview build now first runs the unchanged constant-direction review, stages its source-bound JSON output, and launches a separate interactive validation process using that exact file. Normal preview startup requires a valid profile library with matching source hashes. Each operator retains independent contact offsets and lift; normalized phase and facing-relative angular interpolation sample adjacent profiles, with a bounded stride multiplier used for body speed and inversely applied to source phase distance. Per-tick offset changes and pelvis lift are limited; native IK preserves the original pose if the proposed correction is unreachable, with bounded reduced-offset attempts before fallback. Pause preserves the displayed pose and phase; idle resets correction state. No optimizer executes during live route ticks.

The second smoke run covers the previous route, pause/edit, waypoint and eight-direction tests plus additional intermediate-angle segments. It checks finite displayed foot positions, peak world step, correction use and rejection counts. These are dynamic safety/regression checks, not a full arbitrary-angle contact-quality or visual approval. The interpolated intermediate directions and turning transitions have not individually been calibrated, and phone performance is not yet measured. Production catalog remains unchanged; no APK unless explicitly requested.

### PR #236 live review correction

The initial live smoke failed, despite the eight constant-direction profiles and all sixteen rig replays passing: 789 live movement frames, 258 intermediate-angle frames, 699 corrected frames, zero rejected IK frames, but a peak world-space foot step of 0.45124 m exceeded the unchanged 0.18 m gate. Abrupt requested direction changes are a suspected cause, not yet confirmed. Crossfade direction changes of 30 degrees or more from the current displayed pose without resetting gait phase; small changes continue the existing transition. Select live gait and contact profiles using actual displayed yaw rather than target facing while turning. Record per-foot peak frame, gait weights, phase, facing and transition state for investigation. Require multiple actual direction transitions in the same live test and preserve the original step limit. Route geometry, collision and asset approval remain unchanged. The correction requires another native CI run before it can be considered verified.

## Initial crouch stance and forward locomotion

PR #236 passed both workflows after the direction-change correction. The live route reviewed 789 moving frames, including 258 intermediate-angle frames and 15 abrupt direction transitions. 710 frames applied IK, with zero rejected frames; maximum world foot step fell from 0.45124 to 0.09024 m, below the unchanged 0.18 m gate. The eight controlled contact profiles still passed on both rigs.

The next preview batch stages the existing CC0 calibrated crouch idle and forward walk candidates (native forward direction [0.018685, 0.999825], estimated speed 0.689208 m/s, fitted contact residual 0.067787 m/s). Each operator has an independent requested and current stance. A stance command reserves 0.36 simulation seconds for pose transition, freezes under tactical pause, and does not consume route movement or waypoint action time. Reversing a request settles to the new pose rather than leaving an interrupted pose. Standalone stance changes are allowed without a route. The crouch movement uses the forward clip at its measured cadence; free-facing movement turns to the route before walking, and a fixed/look-facing route outside the 12-degree forward tolerance stops with an explicit explanation. Standing collision dimensions are retained conservatively; crouching does not yet permit low-ceiling traversal. No sideways/backward crouch clip is fabricated. This batch does not add waypoint stance actions or dedicated recorded stance-change and crouched turning animations.

The native live smoke adds a paused mid-transition, forward crouch route, stationary negative control for unsupported crouched strafe, and standalone return to standing, checking both stance independence and maximum world foot displacement. CI and device/visual review remain pending. No production asset approval or APK request.

## Waypoint stance actions

PR #237 passed both workflows: 57 crouched walking frames, standing pelvis height 0.867793 m, crouched pelvis height 0.419913 m, peak world foot step 0.089310 m, independent operator stance, mid-transition pause and unsupported-direction guard all passed. Standing locomotion remained green.

Add contextual Crouch here and Stand here actions to the existing ordered waypoint sequence. The action runner requests stance once and holds the waypoint until the simulation-owned transition settles; it does not advance the stance clock, consume route movement or release the node early. Subsequent wait and go actions retain their original timing and ordering. Tactical pause freezes the transition. Manual stance requests cannot interrupt a pending waypoint sequence. The native preview fixture authors crouch plus wait at an intermediate waypoint and stand at the endpoint, checks both exact node holds, subsequent crouched movement, final standing state, other-operator independence and the original 0.18 m peak foot-step gate.

The forward-only crouch guard and conservative standing collision height remain unchanged. Dedicated recorded transition/turning animations, lateral/backward crouch movement, visual and Android performance review remain pending. CI required; no APK.

## Crouched directional source and native candidate review

PR #238 passed both workflows. The authored waypoint route completed crouch and stand actions, with 35 crouched walking frames and peak world foot step 0.117256 m. Previous standing and direct stance tests remain green.

Ian Mason's 100STYLE dataset contains Crouched_FW, Crouched_BW and Crouched_SW recordings (https://www.ianxmason.com/100style/; CC BY 4.0). Reuse the pinned rxr1 mirror revision, engine GLBs and exact LFS metadata/digest checks from the standing intake. The crouched files' availability at that revision must be confirmed by CI; their individual digests are not yet independently verified. No paid source or raw asset commit.

Search up to eight independent recording sections for each of four cardinal directions, retain the existing seam and source-motion gates, rank requested-axis world slip, and measure knee flexion and pelvis-to-ankle height relative to leg length. Export only a qualified source loop for each direction; explicitly report unavailable or blocked directions without mirroring or generating missing movement. Retarget in a separate review directory and perform GLB and actual Godot native playback checks. The classifier compares native pelvis height with the verified standing and crouched controls, checks direction, velocity, ground height, loop continuity, requested-axis slip and phase alignment. These thresholds are initial crouch-specific posture gates, not evidence of visual quality. A completed review may report zero passing candidates; that is not a gameplay approval.

Existing standing locomotion, direct and waypoint stance, and forward-only crouch remain unchanged. Arbitrary-angle blending, live IK and actual turning/stance animation quality are separate subsequent gates. No APK or production asset promotion.

## Bounded crouch-depth adaptation

PR #239 passed all four workflows, confirmed all three pinned recordings and extracted four authentic cardinal loops. Native calibration rejected all four. Source median knee flexion was only 26.52–29.96 degrees and pelvis-to-ankle ratios 0.9319–0.9396, indicating shallow source crouches rather than a proven retargeting-only failure. Native median pelvis heights (forward/back/left/right) were 0.83309/0.82471/0.83603/0.83029 m; standing control was 0.86826 m and existing crouch-walk control 0.46610 m. Requested-axis median slip was 0.14811/0.17985/0.29039/0.23405 m/s. Forward also had 0.04063 m toe penetration. Preserve the selected four cycles for direct comparison.

For isolated crouch review only, test a clearly labeled derived-motion adaptation with target median pelvis height 0.70, 0.72 or 0.74 m (moderate crouch, not yet matched to the existing deep crouch). Maximum constant lowering is 0.20 m, floor datum lift 0.05 m, and angular changes 45/50 degrees for thigh/calf. Both legs solve toward original world ankle trajectories plus constant lift; verify unchanged segment lengths, foot orientations and all four foot/toe positions within 0.003 m. Reject an entire infeasible cycle before committing keys, then verify committed poses. Contact fitting follows adaptation. Record source scaled pelvis height, original target height, chosen correction and modified-motion provenance. Compare native adapted pelvis median and peak against bake within 0.005 m. Existing quality thresholds and standing retarget/contact defaults are unchanged. No claim of authentic newly recorded deep-crouch animation, visual approval, or runtime integration. Lateral contact problems may persist even when stance depth improves. CI is required; no APK.

## Independent crouched directional cycle reselection

PR #240 merged with all four workflows passing. All four posture adaptations applied: forward/back/left/right median native pelvis height 0.70016/0.72000/0.69998/0.70000 m, adapted knee flexion 83.92/75.29/78.52/73.89 degrees. Forward passed native calibration; backward and both lateral directions remained blocked. Requested-axis slip was 0.14811/0.17985/0.29040/0.23404 m/s. Standing and waypoint stance smoke remained green.

Preserve all four original recording windows exactly (2682–2715, 798–833, 1960–2008, 81–120 respectively). Search up to twenty independent sections per blocked direction, retain up to three nonadjacent alternatives per direction, and apply the same source seam, contact, posture adaptation, native import and classification gates. Compare at most thirteen clips. Select only native calibration candidates, ordered by measured requested-axis slip, fitted contact residual, moderate posture consistency and stable ID. A better source score alone is not sufficient. Enforce source-cycle digest, recording identity, frame range and retarget digest provenance in the shortlist and test rejection of blocked or mismatched candidates.

This is a bounded reselection batch, not a relaxation of native quality thresholds or automatic live promotion. The original forward crouch and standing movement remain intact. Moderate crouch profiles still differ from the existing deeper crouch; subsequent stance-consistent blending and 60 Hz native live review are required. No APK.

## Requested-axis lateral contact fitting

PR #241 passed all four workflows, reviewed ten actual clips and qualified three clips across two directions. Selected forward remained frames 2682–2715, axis slip 0.148108 m/s. Selected backward alternative 1, frames 138–172, reached 0.136449 m/s, versus the original 0.179850 m/s. Best lateral candidates remained blocked: left alternative 2 at 0.224228 m/s and right alternative 1 at 0.228674 m/s. Keep existing source windows and all standing/forward/backward processing unchanged.

For lateral crouch candidates only, add a constrained per-foot periodic optimization after the existing retarget, posture adaptation and contact pass. Optimize displacement against the intended movement axis, comparing both fitted contact residual and projected-axis world slip. Explore bounded speed hypotheses and robust versus quadratic losses; enforce existing 0.065 m offset and 0.018 m per-sample correction limits and closed offset seams. Measure actual IK results, reject new contact gate failures or abrupt foot motion, retain improved complete keyed cycles and independently verify keyed foot trajectories. The actual native classifier and selection contract are unchanged. Fixtures check periodic bounds, ranking and stationary-motion rejection. These corrections are derived animation changes, not authentic additional capture; successful native calibration would still require stance-consistent blend and live route testing. No gameplay promotion or APK. CI pending.

## Moderate crouch blended contact review

PR #242 passed all four workflows, with seven of ten native candidates passing and four directional selections. Selected forward/backward/left/right source windows are 2682–2715, 138–172, 543–577 and 192–232; measured requested-axis slip is 0.148108/0.136449/0.090927/0.082601 m/s respectively. The selected median pelvis heights are approximately 0.70 m. Keep these exact source-cycle digests and verify each regenerated retarget GLB against its measured shortlist and quality report. Phase-align all four against the selected moderate forward clip rather than the old deep crouch control.

The separate native review loads both complete navy and charcoal equipped operators, tests four cardinal and four diagonal blends with the existing distance-driven pose sampler at 60 Hz, and measures actual displayed feet and pelvis height. Use existing bounded world contact correction and the unchanged contact classifier. Round-trip each correction profile through JSON and independently replay it on both equipped rigs; require matching slip within 0.003 m/s and posture consistency for any qualified profile. Initial moderate-crouch review posture bounds: median 0.63–0.77 m, minimum 0.58 m, maximum 0.81 m. These are review-only bounds, not approval of the visual stance. A blocked direction is reported explicitly; only passing profiles enter the report, and CI distinguishes review completion from quality qualification. Source identities and both replays are required for all eight directions.

The existing deep-crouch idle/forward route system is intentionally unchanged. The new moderate crouch needs a matching idle, validated stance transitions, dynamic direction interpolation and live route testing before replacing it. No APK or production asset promotion; visual and Android performance remain unverified.

## Final forward-diagonal refinement

PR #243 merged after an explicit GDScript Boolean typing correction, with all three workflows passing. Seven of eight moderate-crouch directions qualified on both equipped rigs. The forward-negative-X diagonal remained blocked solely for world contact slip: 0.264585 m/s before correction and 0.157885 m/s after, above the unchanged 0.15 m/s limit. Both independent replays agreed. All posture checks passed.

Retain the original seven passing directions and default standing/contact fitter. For the remaining blocked diagonal only, explore six existing-range stride hypotheses, four lower regularization/robust-loss settings and both robust and quadratic fits. Preserve the 0.065 m offset limit, 0.009 m per-sample step limit, original floor and anatomical IK limits, periodic seam, and unchanged native classifier. Only select a measured improvement over the previous candidate. Require both rig replays again, report original/refined slip, and reject regressions in any of the seven previously qualified directions. New settings are optional review-only parameters; no per-frame optimization or gameplay changes. CI verification pending. Matching moderate idle, live transitions and actual device review remain separate gates. No APK.

## Moderate crouch idle and transition review

PR #244 merged with both workflows passing. All eight moderate-crouch directions qualified on both equipped rigs. The last forward-negative-X diagonal improved from 0.264585 to 0.131914 m/s, below the unchanged 0.15 m/s gate, using robust constrained fitting with stride scale 0.85 and maximum correction offset 0.028837 m. All eight profiles must now remain qualified.

Bake a separate moderate idle from the pinned CC0 Idle_crouching recording, retaining its genuine stationary motion. Try target pelvis heights 0.70, 0.68 and 0.66 m using bounded upward/downward translation and the same world-ankle IK, limb length, foot orientation and trajectory checks. Idle-specific review permits a maximum pelvis raise of 0.34 m and up to 60/75 degrees of thigh/calf adaptation; this is an explicitly modified motion, not new capture. Preserve original standing and deep-crouch idle assets. Classify actual native stationary foot trajectories against the original idle, including the existing idle speed/contact thresholds and horizontal trajectory divergence limit 0.005 m. If no suitable idle exists, report blocked and skip dependent transitions.

If the idle passes, review standing to moderate idle, start/stop travel in all eight qualified directions, and return to standing on both equipped rigs (sixteen fixtures). Use the actual distance-driven pose sampler, per-actor rate-limited contact profile application and simulated world translation at 60 Hz. Measure world foot step, toe penetration, stance depth, stationary root movement and rejected IK frames. Existing 0.18 m peak step limit remains unchanged. Report blocked fixtures instead of silently promoting them. This is an isolated review, not live gameplay integration, dedicated stance motion capture or a visual/device approval. No APK.

## Moderate transition floor correction

PR #245 merged after all four workflows passed, including immutable motion source caching and bounded retries for HTTP 429. Moderate idle qualified at median native pelvis height 0.700000 m, with maximum horizontal foot trajectory divergence below 0.000002 m. Eight directional blends remain qualified on both rigs. Fourteen of sixteen stance/start-stop fixtures passed. Both backward fixtures failed solely because minimum toe height reached -0.041540 m against the existing -0.040 m threshold; peak world foot step remained 0.052942 m and no contact IK frames were rejected.

Add per-actor transition floor guard after fresh pose/contact sampling, with target minimum toe height -0.015 m, maximum additional pelvis lift 0.035 m and maximum change 0.003 m per 60 Hz sample. Preserve horizontal travel, foot orientations and limb lengths; check actual four-foot vertical translation and restore on failure. Do not repeatedly apply to held poses. Review all sixteen uncorrected and corrected fixtures and reject regressions, verify bounds and independent state, release smoothly when no lift is needed. This is a bounded presentation correction, not a physical floor lock or an authentic stance-transition recording. Existing tolerances and gameplay remain unchanged. Native CI results pending; live route integration remains gated on transition qualification. No APK.
