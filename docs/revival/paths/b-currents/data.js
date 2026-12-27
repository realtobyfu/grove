/* All content here is invented for the prototype. No real person or publication is quoted. */
const SEED = {
  currents: [
    { id:'autonomy', q:'What should an agent be allowed to decide on its own?',
      stand:'Whatever it can undo. It acts alone where a step is cheap to reverse, and asks before anything leaves the machine.',
      standDate:'12 December',
      earlier:[
        {date:'3 November', text:'Almost nothing. I approve every command, and I read each one.'},
        {date:'21 November', text:'Reading files yes, writing files no.'}],
      used:[{date:'14 December', text:'Rewrote my release script so the agent stops before it pushes. Everything earlier runs unattended.'}],
      order:['p1','p2','f1','p5','p6'],
      draft:'I used to think the question was how much I trust the agent. It is not. It is how much a mistake costs to take back.\n\nThat gives me a rule I can apply without thinking about the model at all.' },
    { id:'tools', q:'How small can a tool’s interface get before it stops helping?',
      stand:'Small enough that I could describe it from memory. Two verbs and a path has beaten every rich tool I have written.',
      standDate:'2 December', earlier:[{date:'9 October', text:'More tools means more ability. Add one for each job.'}], used:[],
      order:['p7','p8','p2','p9'], draft:'' },
    { id:'evals', q:'How do I know it got better, and not just different?',
      stand:'I don’t yet. I keep twenty old failures and rerun them. That catches going backwards, not going forwards.',
      standDate:'28 November', earlier:[], used:[{date:'30 November', text:'Saved the first twenty failures as fixtures.'}],
      order:['p10','p11','p1'], draft:'' },
    { id:'actors', q:'When does Swift concurrency make code clearer, and when does it only move the bug?',
      stand:'Clearer when one actor owns one thing. Worse when I add an actor to silence a warning.',
      standDate:'19 November', earlier:[], used:[], order:['p12','p13'], draft:'' },
    { id:'cheap', q:'What is still worth doing slowly when code is cheap?', resting:true,
      stand:'Naming. Deciding what not to build.', standDate:'6 September', earlier:[], used:[], order:['p14'], draft:'' }
  ],
  works: {
    reversible:{ title:'Reversible by Default', src:'Sample Systems Notes', kind:'Sample essay', min:7, route:'read/reversible', near:'autonomy', progress:.4 },
    leash:{ title:'The Case for a Longer Leash', src:'Example Agents Weekly', kind:'Sample newsletter', min:6, near:'autonomy' },
    narrow:{ title:'Interface Width in Coding Agents', src:'Sample preprint 014', kind:'Sample PDF', min:22, route:'pdf/narrow', near:'tools', progress:.2 },
    verbs:{ title:'Two Verbs and a Path', src:'Example Toolmaker’s Blog', kind:'Sample essay', min:5, near:'tools' },
    manners:{ title:'Evals Are Tests With Worse Manners', src:'Example Agents Weekly', kind:'Sample newsletter', min:8, near:'evals' },
    twenty:{ title:'Twenty Failures Are Enough to Start', src:'Sample Lab Journal', kind:'Sample essay', min:9, near:'evals' },
    owners:{ title:'An Actor Is an Owner', src:'Sample Swift Letter', kind:'Sample essay', min:11, near:'actors' },
    hops:{ title:'Counting Hops', src:'Sample Swift Letter', kind:'Sample essay', min:6, near:'actors' },
    slow:{ title:'Slow Names', src:'Example Craft Quarterly', kind:'Sample essay', min:10, near:'cheap' },
    asks:{ title:'Ask Early, Ask Once', src:'Sample Systems Notes', kind:'Sample essay', min:4, near:'autonomy', unread:true },
    dryrun:{ title:'What a Dry Run Leaves Out', src:'Sample Lab Journal', kind:'Sample essay', min:9, near:'autonomy', unread:true },
    schema:{ title:'Your Schema Is a Prompt', src:'Example Toolmaker’s Blog', kind:'Sample essay', min:7, near:'tools', unread:true },
    drift:{ title:'Drift You Can Read', src:'Example Agents Weekly', kind:'Sample newsletter', min:5, near:'evals', unread:true },
    sendable:{ title:'Sendable Is a Promise', src:'Sample Swift Letter', kind:'Sample essay', min:8, near:'actors', unread:true },
    r1:{ title:'The Reviewer Is the Slow Part', src:'Example Craft Quarterly', kind:'Sample essay', min:8, near:'autonomy', unread:true, feed:true },
    r2:{ title:'Reading Diffs You Did Not Write', src:'Sample Lab Journal', kind:'Sample essay', min:12, near:'autonomy', unread:true, feed:true },
    r3:{ title:'Smaller Changes, Again', src:'Sample Swift Letter', kind:'Sample essay', min:4, near:'autonomy', unread:true, feed:true },
    r4:{ title:'A Queue of One', src:'Example Craft Quarterly', kind:'Sample essay', min:6, near:'autonomy', unread:true, feed:true },
    m1:{ title:'Notes the Agent Leaves Itself', src:'Example Agents Weekly', kind:'Sample newsletter', min:7, near:'tools', unread:true, feed:true },
    m2:{ title:'Forgetting on Purpose', src:'Example Toolmaker’s Blog', kind:'Sample essay', min:9, near:'tools', unread:true, feed:true },
    m3:{ title:'A File Is a Long Memory', src:'Sample Systems Notes', kind:'Sample essay', min:5, near:'tools', unread:true, feed:true },
    far:{ title:'How Orchards Are Pruned for the Tenth Year', src:'Example Craft Quarterly', kind:'Sample essay', min:14, near:null, unread:true, feed:true }
  },
  passages: {
    p1:{ work:'reversible', date:'12 December', text:'Trust is the wrong unit. The useful question about any step is what it costs to take back.', words:'This is the turn for me. It moves the question off the model and onto the action.' },
    p2:{ work:'verbs', date:'2 December', text:'A tool that can only read a file and replace a line has very few ways to surprise you.', words:'Small interfaces are a kind of permission. I had filed that under tools only.' },
    p3:{ work:'asks', date:'14 December', text:'An interruption at step nine costs more than the same question at step one, because by then the plan depends on the answer.', words:'' },
    p4:{ work:'leash', date:'8 December', text:'Approval prompts train people to click yes. After the fortieth one, nobody is reviewing anything.', words:'', against:true },
    p5:{ work:'reversible', date:'12 December', text:'Undo has to be real. A branch is an undo. An email is not.', words:'' },
    p6:{ work:'narrow', page:4, date:'5 December', text:'Agents given a narrow interface asked for help earlier, and at more useful moments.', words:'So the interface sets when it asks. I had been trying to do that with instructions.' },
    p7:{ work:'verbs', date:'1 December', text:'Every optional argument is a question you have asked the model to answer before it can start.', words:'Same reason I dislike long initialisers in Swift.' },
    p8:{ work:'narrow', page:2, date:'5 December', text:'Width, not count, predicted failure: six tools with one argument each did better than two tools with six.', words:'' },
    p9:{ work:'schema', date:'6 December', text:'The model reads your parameter names more carefully than your documentation.', words:'Names are the interface.' },
    p10:{ work:'twenty', date:'28 November', text:'Begin with failures you have already seen. You know they happen, and you know what better looks like.', words:'Twenty was enough to stop me arguing with myself.' },
    p11:{ work:'manners', date:'27 November', text:'A score that moves without telling you which cases moved is a mood, not a measurement.', words:'' },
    p12:{ work:'owners', date:'19 November', text:'Ask what the actor owns. If the answer is a list, you have a class with a queue in front of it.', words:'I have two of these. Both were added to quiet a warning.' },
    p13:{ work:'hops', date:'17 November', text:'State you checked before an await is a rumour by the time you come back.', words:'' },
    p14:{ work:'slow', date:'6 September', text:'A name chosen in a hurry is paid for by every person who reads it afterwards.', words:'' }
  },
  forks: { f1:{ a:'p3', b:'p4', stake:'Both want fewer prompts. One says ask sooner, the other says stop asking. It depends on whether I can name the risky step in advance.' } },
  loose:['p15'],
  unnamed: {
    review:{ words:['reviewer','diff','queue','waiting'], line:'The code arrives in minutes and then waits three days for someone to read it.', lineWork:'r1', near:'autonomy', works:['r1','r2','r3','r4'], sources:3,
      ex:{ r1:'The code arrives in minutes and then waits three days for someone to read it.', r2:'You read your own code for memory. You read an agent’s code for intent, and there is none to find.', r3:'The size of a change is the only thing about it a reviewer can control.', r4:'One change at a time, finished, before the next one is allowed to begin.' } },
    memory:{ words:['notes','forget','memory','file'], line:'What it writes down for itself is the closest thing it has to an opinion.', lineWork:'m1', near:'tools', works:['m1','m2','m3'], sources:3,
      ex:{ m1:'What it writes down for itself is the closest thing it has to an opinion.', m2:'Deleting a note is a decision too, and usually the better one.', m3:'A plain file outlives the session, the model and the plan.' } }
  }
};
SEED.passages.p15 = { work:'dryrun', date:'16 December', text:'A dry run shows you the plan. It cannot show you what the plan forgot.', words:'' };

const ARTICLE = { id:'reversible', dek:'On choosing which steps a machine may take alone.', body:[
  ['p','Most arguments about autonomy begin with trust. How good is the model, how often is it wrong, would you let it near your repository. These are fair questions and they have no stable answer, because the model changes every few months and your repository does not.'],
  ['p','Trust is the wrong unit. The useful question about any step is what it costs to take back. That question has an answer today, it will have the same answer after the next release, and you can work it out without running anything.'],
  ['h','What counts as undo'],
  ['p','Take the ordinary list of things an agent does in an afternoon. It reads files, edits them, runs the tests, installs a package, opens a pull request, posts a comment, deploys. Sorted by difficulty, the list is a muddle. Sorted by the price of reversal, it falls into two halves with a clear gap between them.'],
  ['p','Undo has to be real. A branch is an undo. An email is not. A deleted row with a backup you have never restored is somewhere in between, and it is wiser to count it as gone.'],
  ['c','enum Step {\n    case local(undo: () throws -> Void)\n    case outward(ask: String)\n}\n\nfunc run(_ step: Step) async throws {\n    switch step {\n    case .local:            try await perform(step)\n    case .outward(let ask): try await confirm(ask)\n    }\n}'],
  ['p','The type above is the whole policy. A step either knows how to undo itself or it carries the question it must ask. There is no third case for steps that are probably fine.'],
  ['h','The cost of asking'],
  ['p','Asking is not free either. Each question stops the work and spends some of your attention, and attention runs out faster than you expect. A system that asks about everything has only moved the risk from the machine to a tired person.'],
  ['p','So spend questions where they buy something. One question, asked at the edge, about the thing that cannot be called back, is worth more than thirty asked along the way.'],
  ['p','You will still be wrong sometimes. The point of the rule is not to prevent mistakes. It is to make sure that the ones you did not foresee are the cheap ones.']
]};

const PDFDOC = { id:'narrow', pages:9, page:4,
  left:[
    ['h','3.2  When agents ask'],
    ['p','We recorded each point at which an agent stopped to ask the operator a question. Agents given a narrow interface asked for help earlier, and at more useful moments. Operators rated these questions as necessary more often than those from the wide condition.'],
    ['p','One reading is that a narrow tool fails in plain sight. When the only verbs are read and replace, a step that needs something else cannot be improvised, and the agent has to say so.'],
    ['p','A wide tool offers a near match for almost any need. The agent takes the near match, and the mistake appears several steps later, in a place that no longer resembles its cause.']],
  right:[
    ['fig',''],
    ['p','The gap closes on short tasks. For work of fewer than five steps we saw no difference between the conditions, and operators preferred the wide interface because it needed fewer turns.'],
    ['h','3.3  Limits'],
    ['p','All tasks came from a single codebase. We did not vary the model, and the operators knew which condition they were in. The result should be read as a reason to try narrow tools first, not as a rule.']],
  left2:[
    ['h','4  Discussion'],
    ['p','The usual advice is to give an agent more tools as its tasks grow. Our results point the other way. What helped was fewer decisions per call, and a tool with six optional arguments asks for six decisions each time it is used.'],
    ['p','This suggests a cheap first experiment for anyone building such a system. Take the widest tool, split it by its most used argument, and rerun the tasks that already fail.'],
    ['p','We would expect the gain to shrink as models improve at choosing arguments. We would not expect it to vanish, because the operator still has to read what was called.']],
  right2:[
    ['p','A narrow interface also changes the record left behind. A list of plain calls can be read by a person in order. A list of wide calls has to be decoded first, and in practice nobody decodes it.'],
    ['h','4.1  What we would do next'],
    ['p','We would repeat the work with several codebases and with operators who do not know the condition. We would also measure how long each question took to answer, since a well timed question that takes ten minutes is not obviously a bargain.']]
};
