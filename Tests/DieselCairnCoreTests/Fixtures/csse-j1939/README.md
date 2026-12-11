# CSS Electronics J1939 Data Pack excerpt

`freightliner-108sd-first30s.candump` is the first 30 seconds (extended-ID frames only) of one log from the
CSS Electronics J1939 Data Pack, converted to candump text. Real heavy-duty bus traffic: address claims,
BAM-delivered DM1, EEC/TCM broadcasts.

- Source and download (needs their newsletter signup): https://www.csselectronics.com/pages/j1939-data-pack-heavy-duty
- Permission: email from CSS Electronics, 2026-12-07. Small excerpts as test vectors are fine if we credit the
  source and link to the page above.
- **Do not add the pack's DBC files, or large portions of the logs, to the repository.** Send users to the page above.
- Full pack lives only in the git-ignored `archive/datasets/`; `scripts/mf4_to_candump.py` converts MF4 to candump.
