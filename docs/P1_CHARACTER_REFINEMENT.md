# P1.7e — character presentation refinement

DEV 300 device review confirmed imported skeletal model visibility after the metre-space conversion. The articulated renderer stays the default while the skeletal mode is reviewed.

The optional shared-world model gets separate matte material instances; original color and normal textures remain, metallic/roughness maps are replaced by conservative scalar settings for this trial. Gait-mode changes blend from the previous local bone pose over 0.16 seconds of unpaused time, using the existing displacement-driven animation phase. This is a transition treatment, not full directional blend-tree or foot IK. The full-screen vertical camera uses a 28-degree FOV rather than 48 degrees, increasing camera distance for the same ground coverage and reducing elevated silhouette displacement. The inset retains its original FOV. Ground touch mapping, collision dimensions and routes remain unchanged.

Acceptance: existing imported pose bounds tests, synthetic pose interpolation, matte material tests, and existing pan/zoom ray agreement. On Android compare the same room and zoom, enable skeletal model, inspect head/feet, walk forward/backward/sideways, change direction and pause. Material settings and camera focal length are provisional; remaining facing calibration and foot planting need visual verification. No FPS or final art-quality claim.
