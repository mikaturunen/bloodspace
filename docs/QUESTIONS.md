# Questions and answers

Every question an agent raised during the build, with its answer. Look here before asking. The
orchestrator adds entries; agents send questions to it.

An answer comes from the first of these that settles it: the user's words, `CLAUDE.md`,
`docs/PLAN.md`, the AeroSpace source at the reference commit, an experiment. An entry marked
**User** needs a decision only the user can make. Work around it and go on with something else.

Format:

```
## Q<number>: <question>
- Asked by: <task>, <date>
- Answer: <answer>
- Based on: <source, file:line or experiment>
- Changed: <contract, file or check that changed, or "nothing">
```
