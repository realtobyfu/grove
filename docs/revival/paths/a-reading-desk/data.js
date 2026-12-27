/* All articles, sources, people-free bylines and notes below are INVENTED SAMPLES.
   Texts are shortened; the reading times stand in for full-length pieces. */
window.GROVE_DATA = (() => {
  const h = t => ({ h: t }), code = t => ({ code: t });
  const items = [
    { id: 'loop', title: 'Keep the loop small', source: 'Field Notes on Agents', mins: 14, progress: 0.42, board: 'agents', where: 'desk', stop: 5, last: 'Yesterday, 21:40', body: [
      'An agent is a loop with a model inside it. It reads the task, takes a step, looks at what changed, and decides what to do next. Most failures are blamed on the model. A good share of them belong to the loop.',
      h('Check after every step'),
      'The most useful habit is also the plainest. After each step, run a check that does not depend on the model’s opinion: a build, a test, a type check, a file that must exist. A check at the end tells you that something broke. A check after every step tells you which step broke it.',
      'People skip this because checks are slow, so that is the first thing to fix. If the test suite takes ten minutes, the agent will take ten steps between runs, and each step will build on the mistakes of the one before it.',
      h('State goes stale while you wait'),
      'A long tool call is a gap in what the agent knows. State it read before the call may have changed by the time the call returns. Files move, another process writes, a person edits the same line. The agent carries on with the version it remembers.',
      'The remedy is dull and it works: read again after every wait. Load the value, compare it with what you expected, and only then write.',
      code('for step in plan {\n    let before = try read(step.files)\n    try await agent.apply(step, to: before)\n\n    guard try await check(step) else {\n        return .stopped(at: step)\n    }\n}'),
      h('Context has a price'),
      'Every line carried forward has to be read again at the next step. A long context feels like memory and behaves like a pile: the instruction that matters is somewhere in it. Keep the goal, the last result and the next step. Put the rest in a file the agent can open when it needs it.',
      'This is also the case for plain retrieval. If the agent can search for a passage when it needs one, it does not have to carry every document from the start.',
      h('Decide when to stop'),
      'A small loop needs a clear way out. Give it a budget of steps, a check that means finished, and a rule for handing the work back to a person. An agent with no stopping rule will keep going, and it will look busy while it does.',
      'The model is no better for any of this. Its mistakes are just cheaper to find, and that is most of what the person running it can control.',
    ]},
    { id: 'handback', pdf: true, title: 'When to hand work back: stopping rules for tool-using agents', source: 'Sample preprint', mins: 32, progress: 0.18, board: 'agents', where: 'desk', stop: 5, last: 'Sunday', body: [
      h('Abstract'),
      'An agent that can act without limit needs a reason to stop. We describe three stopping rules for tool-using agents: a budget of steps, a check that defines finished, and a hand-off to a person. We argue that the three answer different questions and should not be traded against each other.',
      h('1  Introduction'),
      'Most descriptions of agent loops explain how a run begins and how each step is chosen. Few explain how the run ends. In practice the ending is where cost and trust are decided, because a run that ends badly has to be read by a person from the start.',
      h('2  Three rules'),
      'A budget is the simplest rule. It bounds the cost of a bad plan and says nothing about the quality of the work. An agent that has spent its budget of steps is not finished. It has only run out.',
      'A check defines what finished means. The check must be written before the run starts, and the agent must not be able to edit it. Otherwise the agent may change the check instead of the work.',
      'A hand-off returns the work to a person with three things: what was tried, what changed, and the question that blocked the run. A hand-off without the question is only an interruption.',
      h('3  Combining the rules'),
      'The rules compose in a fixed order. The check is asked first after every step, because a finished run should not spend more. The budget is asked second. The hand-off is asked last, when the agent repeats a step without changing the state of the files.',
      'We note one failure that none of the rules catches. A run can pass its check, stay inside its budget and still solve the wrong problem. Only the person who wrote the task can see that, which is a reason to keep runs short enough to read.',
    ]},
    { id: 'owner', title: 'One owner for every value', source: 'Notes from a SwiftUI Codebase', mins: 9, progress: 0.7, board: 'swift', where: 'desk', stop: 1, last: 'Last week', body: [
      'State in a SwiftUI view should have one owner. If two views each keep a copy of the same value, one copy goes stale and nothing tells you which. Pass a binding, or pass the model.',
      'An observable model tracks the properties a view reads in its body. A view that never reads a property is not updated when that property changes, so small views that read little are also the cheap ones.',
      'When a value can be computed from another value, compute it. Stored copies need a rule for keeping them in step, and the rule is what people forget.',
    ]},
    { id: 'actors', title: 'What an actor does not promise', source: 'Notes from a SwiftUI Codebase', mins: 11, progress: 1, board: 'swift', where: 'library', finished: '3 Nov', sentence: 'An actor stops two tasks touching state at once. It does not stop the state changing while I wait.', body: [
      'An actor lets one task touch its state at a time. That rules out data races. It does not rule out surprise, because an actor can run other work whenever one of its methods is suspended.',
      'Every await inside an actor method is a point where other calls can run. State you read before the await may have changed by the time the method resumes. Read the value again after the wait, or finish the change before you suspend.',
      'A common repair is to keep the running task in a dictionary, so a second caller waits for the same download instead of starting another.',
    ]},
    { id: 'longrun', title: 'In defence of the long run', source: 'The Unattended Build', mins: 8, progress: 1, board: 'agents', where: 'library', finished: '12 Sep', sentence: 'Argues that strong agents can be judged on the result alone. I think that only holds when a failed run is cheap.', body: [
      'A capable agent can plan, make a mess halfway, and tidy it before the end. Stopping it for a check after every step costs time and breaks the plan it was following.',
      'Judge the result at the end. If the build passes and the tests pass, the steps in between are nobody’s business.',
      'The cost of a long run is mostly waiting, and waiting is cheap if you have something else to do.',
    ]},
    { id: 'search', title: 'Search first, then ask', source: 'Field Notes on Agents', mins: 12, progress: 1, board: 'agents', where: 'library', finished: '20 Oct', sentence: 'Retrieval fails quietly. Log what was found, because the answer alone will not show what was missed.', body: [
      'Retrieval fails quietly. The agent answers from the passages it was given and has no way to say that a better passage was left out. Log what was retrieved as well as what was answered.',
      'Retrieval keeps the context short. Search for a passage at the step that needs it, and the agent does not have to carry every document from the start.',
      'Small passages are easy to match and hard to understand. Keep a pointer from each passage to its page, so the agent can open the source when the passage is too thin.',
    ]},
    { id: 'tests', title: 'Tests are a spec you can run', source: 'The Quiet Compiler', mins: 10, progress: 0, board: 'swift', where: 'tray', via: 'Following', leaves: 12, body: [
      'A test suite that takes ten minutes gets run once a day. A suite that takes ten seconds gets run after every step. Speed decides how soon you learn that something broke.',
      'Write the failing test before you hand the task over. It says what finished means, in a form the agent cannot argue with.',
    ]},
    { id: 'helpers', title: 'Give each helper one job', source: 'Small Systems Letter', mins: 7, progress: 0, board: 'agents', where: 'tray', via: 'Following', leaves: 11, body: [
      'A helper agent should return a short result and leave its history behind. The caller’s context is the scarce thing. Ask for the answer, the files it changed and the question it could not settle.',
      'Decide before the run when the work comes back to a person. A written rule for handing back is easier to follow than a feeling of being stuck.',
    ]},
    { id: 'tools', title: 'Fewer tools, better named', source: 'Small Systems Letter', mins: 6, progress: 0, board: 'agents', where: 'tray', via: 'You saved this', leaves: 9, body: [
      'Every tool you give an agent is another line in its context and another choice at each step. Take away the tools it has not used and see whether anything breaks.',
      'A tool name is read far more often than its description. Name it after what it changes.',
    ]},
    { id: 'margins', title: 'Why printed books have wide margins', source: 'A Reader’s Workshop', mins: 9, progress: 0, board: null, where: 'tray', via: 'Following', leaves: 6, body: [
      'The outer margin of a printed book is wide because thumbs need somewhere to rest. Readers found a second use for it within a few years, and filled it with arguments.',
    ]},
    { id: 'diff', title: 'Reading a diff like a paragraph', source: 'The Quiet Compiler', mins: 5, progress: 0, board: 'swift', where: 'tray', via: 'You saved this', leaves: 3, body: [
      'Read the test in a diff first. It tells you what the author believed they were changing, and every line after it can be held against that claim.',
    ]},
  ];
  /* para = index into body */
  const marks = [
    { id: 'n1', item: 'actors', para: 1, text: 'State you read before the await may have changed by the time the method resumes.', kind: 'key', note: 'Every await is a place where what I know can expire. Read the state again after the wait, before I write.', date: '3 Nov' },
    { id: 'n2', item: 'longrun', para: 1, text: 'Judge the result at the end.', kind: 'disagree', note: 'A check at the end tells me it broke. It does not tell me which step broke it, so I pay for the whole run again.', date: '12 Sep' },
    { id: 'n3', item: 'search', para: 1, text: 'Search for a passage at the step that needs it, and the agent does not have to carry every document from the start.', kind: 'mark', note: '', date: '20 Oct' },
    { id: 'n4', item: 'owner', para: 0, text: 'one copy goes stale and nothing tells you which', kind: 'key', note: 'When two places hold the same state, delete one of them.', date: '9 Dec' },
    { id: 'n5', item: 'loop', para: 0, text: 'A good share of them belong to the loop.', kind: 'mark', note: '', date: 'Yesterday' },
    { id: 'n6', item: 'loop', para: 2, text: 'A check after every step tells you which step broke it.', kind: 'key', note: 'A check is for finding where the mistake went in. Passing tells me less than I thought.', date: 'Yesterday' },
    { id: 'n7', item: 'handback', para: 1, text: 'a budget of steps, a check that defines finished, and a hand-off to a person', kind: 'mark', note: '', date: 'Sunday' },
  ];
  const boards = [{ id: 'agents', title: 'Agent workflows' }, { id: 'swift', title: 'Swift, properly' }];
  const draft = { title: 'How I want my agents to work', paras: [
    'I keep starting long runs and reading them from the top when they fail. I want runs short enough that I can read all of one.',
    'Rule one. Every step ends in a check the agent cannot edit. If a step has no check, it is too big or I have not understood it.',
    'Rule two. After any wait, read the state again before writing.',
  ]};
  return { items, marks, boards, draft };
})();
