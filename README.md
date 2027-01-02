# ghul-agent

A simple coding agent, written in [ghūl](https://ghul.dev). You ask for a change to a project, and a language model
reads and edits the project's files until the change is made. It runs in a terminal on Linux.

You can also use it as a library, to put an agent in your own program.

## installing it

You need the [`ghul`](https://ghul.dev/ghul-command) command, and `libcurl.so.4`, which most systems already have. To
build the agent:

```sh
cd command
ghul build
```

This writes `command/out/native/ghul-agent`, which you can copy to a directory in your `PATH`.

## choosing a model

The agent sends its requests to a service that is compatible with Anthropic's
[Messages API](https://platform.claude.com/docs/en/api/messages). It was tested with Gemma 4 12B, which
[`llama-server`](https://github.com/ggml-org/llama.cpp) runs on your own computer:

```sh
llama-server --model gemma-4-12b.gguf --jinja --ctx-size 65536 --port 8181
```

The agent uses `http://localhost:8181` unless you give it another address. If the service needs an API key, set the
environment variable `GHUL_AGENT_KEY` to it.

Models sometimes write a malformed tool call. Gemma can write one as text, which `llama-server` can't parse, and other models
can put all of a call's arguments in the first one. The agent then drops that response and asks again, up to three times in a row.

The service gets everything that the model reads, including the text of your files.

## using it

In your project's directory, name the directories that the agent can change:

```sh
ghul-agent --write src
```

Then type what you want. The agent shows each file that it reads and each change that it makes:

```text
> The clock prints 1:5 for 65 minutes. It should print 1:05.
read_file src/clock.ghul
edit_file src/clock.ghul
changed src/clock.ghul
    9 -     text: string => "{hours}:{_minutes % 60}"
    9 +     text: string => "{hours}:{_minutes % 60:D2}"
run
```

The agent doesn't ask before it changes a file. To put back everything that your last request changed, type `/undo`.
If you or another program changed one of those files since then, the agent leaves that file as it is.

Press Ctrl-C to stop a response or a program that is running, and type `/quit` to finish.

The agent stops if it has sent 100 requests to the model for one of your requests. It tells you so, because the change might not be
finished. To let it continue, type `carry on`.

To make one request without a conversation, put it at the end of the command:

```sh
ghul-agent --write src "Add a comment to each function in src/clock.ghul"
```

| option | effect |
| --- | --- |
| `--project <directory>` | the project's directory. If you leave it out, it's the current directory |
| `--write <directory>` | let the agent change files in this directory. You can repeat it |
| `--read <directory>` | let the agent read another directory. You can repeat it |
| `--guide <file>` | append this file to the system prompt. You can repeat it |
| `--reference <file>` | add a tool that looks things up in this file, such as ghūl's reference |
| `--address <url>` | the address of the model's service |
| `--model <name>` | the model's name, if the service has several |
| `--images` | send pictures to the model. Use it only if the model accepts images |
| `--thinking` | show the model's thinking |
| `--thinking-tokens <n>` | set a thinking budget for each response, in tokens. Some services reject this |
| `--max-output <n>` | set the most tokens that a response can have, including its thinking. The default is 16000. If a response reaches this with only thinking, the agent asks once more |
| `--adaptive-thinking` | let the model decide how much it thinks. The newest Claude models need this instead of a budget |
| `--effort <level>` | set the effort, such as `medium` |
| `--cache-prompt` | ask the service to cache the prompt, so that the next request costs less |

After each turn, the agent shows how many tokens the turn used. It counts the tokens that the service wrote to its prompt cache or read
from it separately, because they have different prices.

To use a Claude model, put your API key in the environment variable `GHUL_AGENT_KEY`, and set these options:

```sh
ghul-agent --write src --address https://api.anthropic.com --model claude-opus-5-6 \
    --adaptive-thinking --effort medium --cache-prompt --images
```

The agent tells the model about the mistakes that models often make in ghūl. A small model needs more than that. Give it the
examples from [ghul-agent-guide](https://github.com/ghul-lang/ghul-agent-guide), and let it look things up in
[ghūl's reference](https://github.com/ghul-lang/ghul/blob/main/GHUL.md):

```sh
ghul-agent --write src --thinking-tokens 800 --reference ghul/GHUL.md --guide ghul-agent-guide/guide/examples.md
```

## what the agent can do

The model can:

- list directories, find files by name, read files, and search for text in all files or only in those with a certain name
- edit a file, create a file, replace a file that it has read, and delete a file
- compile the project, and run its program
- run a few lines of ghūl that use the project's functions, and get the value of the last one
- run the project's tests, and get the ones that failed
- find a declaration by name, what is in a type, and everything that uses it
- look something up in a text that you name with `--reference`

### evaluating code

With the tool `evaluate`, the model can try one function without changing your program. For example, it can run
`time_text(65)` to see the text for 65 minutes. The agent compiles the code together with your project's files, and runs it
instead of your program. Each call starts afresh, so the model can't use a variable from an earlier call.

The code can run your program with `run(input, arguments)`, which returns the program's output and exit status. So the model
can try many inputs in one call. You can't call this `run` from your program.

The code can also change, delete and rename your files, for example to replace a name in all of them. It works on a copy of your
project. If it ends without an error, the agent checks its changes and makes them in your project. You see them as you see the
model's other changes, and you can undo them with `/undo`. If the agent can't make one of the changes, it doesn't make any of them.
If your project has more than 2,000 files or 16 MB, the code can only read it.

If the value is a picture, such as a `Raster.IMAGE` from [ghul-raster](https://github.com/ghul-lang/ghul-raster), the model
gets the picture. Any type that implements `Ghul.Renderable` and has a PNG image works in the same way. The model only gets
pictures if you use `--images`, and otherwise it gets the picture's size.

### using a program's window

If you use `--images`, the model can also use a program that opens its window with
[ghul-gui](https://github.com/ghul-lang/ghul-gui) 4.2.0 or later. The model gives the tool `run` a list of steps, such as:

```
click 120 300
type 12+3
key Enter
picture
```

The program then runs in a window that isn't on your screen, and the model gets up to 4 pictures of it. The program still
runs in the sandbox, without a connection to your display.

### running the tests

If the project has tests, the model can run them with the tool `test`, as you do with `ghul test`. The project has tests if its
`ghul-project.json`, or the `ghul-project.json` in its `tests` directory, has a section `test`. The model gets a line for each test that failed.
It can also run only the tests with certain names.

The tests run in the same sandbox as the program, with a timeout of 5 minutes. Run `ghul test` once yourself before you start the
agent, because it fetches the library [ghul-testing](https://github.com/ghul-lang/ghul-testing). The agent checks for tests when
it starts. If you add the first test later, start the agent again.

### pictures

A picture can be up to 2,000 pixels wide and high, and its PNG file up to 1 MB. When you make a new request and the
conversation has more than 8 pictures, the agent removes all but the last 2 from it.

### what it can change and read

After each change to a source file, the model gets the compiler's errors, so it can correct them. It can't run
any other program or use the internet.

It can read the project's directory, and the directories that you name with `--write` and `--read`. It can't read hidden files,
such as `.env` or anything in `.git`.

It can write only in the directories that you name with `--write`. If you don't name one, it can't change anything. In those
directories, it can change and delete any file that isn't hidden, so use Git or make a copy first. The agent rejects a path that
leaves those directories, whether through `..` or a symbolic link. You can't use `--write` with your whole home directory.

The model decides what your project's program does, so the agent runs the program in a sandbox. The code that the model evaluates
runs in one too. The sandbox uses Landlock and seccomp:

- It can't create a socket, so it can't use the network.
- It can only read files in the project that aren't hidden, and the system's own programs and libraries.
- It can only write files in temporary directories, which are deleted when the agent exits. Evaluated code works on a copy of your
  project, and that copy is in one of them.
- It can't read your environment variables, or send signals to processes outside the sandbox.
- It has a memory limit of 256 MB, and a timeout of 10 seconds. The model can choose up to 5 minutes for your program, and the
  tests have a timeout of 5 minutes.

The compiler runs in a sandbox too: it can write only in the project's `out` directory and in temporary directories. It can't
use the network, so build the project once with `ghul build` before you start the agent. That fetches the libraries that
the project uses.

The sandbox needs x86-64, and Linux 6.12 or later with Landlock enabled. On any other system, the model can't compile or
run anything.

## using the library

Name it in your `ghul-project.json`:

```json
"dependencies": {
    "ghul-runtime": { "version": ">=64.7.0" },
    "ghul-agent": {
        "git": "https://github.com/ghul-lang/ghul-agent",
        "version": ">=0.6.0"
    }
}
```

An `Agent.AGENT` needs a model, tools, a system prompt, and a display:

```ghul
let sources = Agent.TEXT_FILES(files, display)
let model = Agent.MESSAGES_MODEL(transport, "default")
let agent = Agent.AGENT(model, Agent.FileTools.all(sources), "You are a coding agent.", display)

let result = await agent.run_turn("Add a comment to each function in src/clock.ghul")
```

The library doesn't open files or use the network itself. You implement these traits for the system that your program
runs on:

| trait | what it does |
| --- | --- |
| `Agent.Files` | reads and writes files, and decides which ones the agent can use |
| `Agent.Transport` | sends a request to the model's service, and streams the response |
| `Agent.Display` | shows the response, the tool calls and the changes |
| `Agent.Analyzer` | starts the compiler, and passes requests to it. You need it only for the tools that use the compiler |
| `Agent.Runner` | compiles the project and runs its program. You need it only for the tools `run` and `test` |
| `Agent.Evaluator` | compiles the project with an extra file, which `Agent.EVALUATION_SOURCE` writes, and runs that in a copy of the project. It also returns what the code changed there. You need it only for the tool `evaluate` |

The library has a display, a system prompt and a prompt loop for a program that runs in a terminal:

- `Agent.TERMINAL_DISPLAY(has_color, shows_thinking)` is a display that writes to standard output.
- `Agent.SystemPrompt.write(project, writable, tools, guides)` writes a system prompt for a ghūl project.
- `Agent.CHAT(agent, sources, terminal)` reads the user's requests. Call `run(read_line)`, with a function that shows a prompt and returns
  the line that the user types.

The files in `command/` implement the other traits for Linux. [ghūl OS](https://github.com/ghul-lang/ghul-os) has its own in `tools/agent/`. To give the model another tool, implement `Agent.Tool`. If the tool's result can have a picture, also implement its
`run_with_picture`.

A model gets pictures only if you set `accepts_images` on `Agent.MESSAGES_MODEL`. If you don't, it gets the text of the result.

`Agent.MESSAGES_MODEL` has more settings for the newest Claude models: `has_adaptive_thinking`, `summarizes_thinking`, `effort` and `caches_prompt`. Set them before
the first turn, and don't change them during a conversation, because the service then can't use its prompt cache.

To continue a conversation after your program restarts, implement `Agent.ConversationLog`, which saves one line at a time. Read the
saved lines into a new `Agent.CONVERSATION`, and give it to the agent before the first turn:

```ghul
let conversation = Agent.CONVERSATION()

Agent.CONVERSATION_LINES.read(saved_lines, conversation)
conversation.save_to(new_log)
agent.resume(conversation)
```

`save_to` writes the whole conversation again, so give it an empty log. The saved lines don't have pictures or the model's thinking.

If the model can be Gemma, use `Agent.GEMMA_MODEL(model)`. It wraps another model, and detects Gemma's malformed tool calls.

`Agent.MESSAGES_MODEL` is the only part that uses the wire format of the Messages API. To use a different API,
implement `Agent.Model`.

## tests

`tests/run.sh` builds the agent and runs its tests. They don't need a model.

`trials/run.sh` gives a model ten small tasks, and checks each result. Use it to compare models:

```sh
trials/run.sh results --address http://localhost:8181 --thinking-tokens 800
```
