# Branches

- `dev` is the main branch. All work is merged into it.
- `stable` is what people have installed. It only moves forward to a commit of `dev` that passed every check, and releases and patches are built from it.
- All other branches start from `dev` and are named after what they do:
  - `feat/...` adds something
  - `fix/...` repairs something
  - `del/...` removes something
- A branch is deleted as soon as it is merged.
