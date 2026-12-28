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

The agent sends its requests to a service that accepts the format of Anthropic's
[Messages API](https://platform.claude.com/docs/en/api/messages). It was tested with Gemma 4 12B, which
[`llama-server`](https://github.com/ggml-org/llama.cpp) runs on your own computer:

```sh
llama-server --model gemma-4-12b.gguf --jinja --ctx-size 65536 --port 8181
```

The agent uses `http://localhost:8181` unless you give it another address. If the service needs a key, set the
environment variable `GHUL_AGENT_KEY` to it.

The service gets everything that the model reads, including the text of your files.

## using it

In your project's folder, name the folders that the agent can change:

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

Press Ctrl-C to stop a reply, and type `/quit` to finish.

To make one request without a conversation, put it at the end of the command:

```sh
ghul-agent --write src "Add a comment to each function in src/clock.ghul"
```

| option | effect |
| --- | --- |
| `--project <folder>` | the project's folder. If you leave it out, it's the current folder |
| `--write <folder>` | let the agent change files in this folder. You can repeat it |
| `--read <folder>` | let the agent read another folder. You can repeat it |
| `--guide <file>` | give the model this text before the conversation. You can repeat it |
| `--reference <file>` | let the model look things up in this text, such as ghūl's reference |
| `--address <url>` | the address of the model's service |
| `--model <name>` | the model's name, if the service has several |
| `--thinking` | show what the model thinks before it replies |
| `--thinking-tokens <n>` | limit how long the model thinks before each reply. Some services refuse this |

A small model doesn't know ghūl. To teach it, give it the guides from
[ghul-agent-guide](https://github.com/ghul-lang/ghul-agent-guide), and let it look things up in
[ghūl's reference](https://github.com/ghul-lang/ghul/blob/main/GHUL.md):

```sh
ghul-agent --write src --thinking-tokens 800 --reference ghul/GHUL.md \
    --guide ghul-agent-guide/guide/language.md --guide ghul-agent-guide/guide/examples.md
```

## what the agent can do

The model can:

- list folders, read files and search for text
- edit a file, create a file, and delete a file that it created
- compile the project, and run its program
- find a declaration by name, what is in a type, and everything that uses it
- look something up in a text that you name with `--reference`

After each change to a source file, the model gets the compiler's errors, so it can correct them. It can't run
any other program or use the internet.

It can read the project's folder, and the folders that you name with `--write` and `--read`. It can't read hidden files,
such as `.env` or anything in `.git`.

It can write only in the folders that you name with `--write`. If you don't name one, it can't change anything. The
agent refuses a path that leaves those folders, whether through `..` or through a link. You can't use `--write` with your
whole home folder.

The model decides what your project's program does, so the agent limits the program when it runs it:

- It can't use the network, or a socket of any other kind.
- It can only read files in the project that aren't hidden, and the system's own programs and libraries.
- It can only write files in a temporary folder, which is deleted when the agent finishes.
- It can't see your environment variables, or send signals to other programs.
- It can use 256 MB of memory, and is terminated after 10 seconds.

The compiler has limits too: it can write only in the project's `out` folder and the temporary folder. It can't use the
network, so build the project once with `ghul build` before you start the agent. That fetches the libraries that the
project uses.

These limits use Landlock, so you need Linux 6.12 or later on an x86-64 computer. On any other system, the model can't
compile or run anything.

## using the library

Name it in your `ghul-project.json`:

```json
"dependencies": {
    "ghul-runtime": { "version": ">=64.7.0" },
    "ghul-agent": {
        "git": "https://github.com/ghul-lang/ghul-agent",
        "version": ">=0.1.0"
    }
}
```

An `Agent.AGENT` needs a model, the tools that the model can call, instructions for the model, and a display:

```ghul
let sources = Agent.SOURCE_FILES(files, display)
let model = Agent.MESSAGES_MODEL(transport, "default")
let agent = Agent.AGENT(model, Agent.FILE_TOOLS.all(sources), "You are a coding agent.", display)

let ending = await agent.ask("Add a comment to each function in src/clock.ghul")
```

The library doesn't open files or use the network itself. You implement these traits for the system that your program
runs on:

| trait | what it does |
| --- | --- |
| `Agent.Files` | reads and writes files, and decides which ones the agent can use |
| `Agent.Transport` | sends a request to the model's service, and reads the reply as it arrives |
| `Agent.Display` | shows the reply, the calls and the changes |
| `Agent.Analyzer` | starts the compiler, and passes requests to it. You need it only for the tools that use the compiler |
| `Agent.Runner` | compiles the project and runs its program. You need it only for the tool `run` |

The files in `command/` implement all of them for Linux. To give the model another tool, implement `Agent.Tool`.

`Agent.MESSAGES_MODEL` is the only part that uses the format of the Messages API. To use a service with another format,
implement `Agent.Model`.

## tests

`tests/run.sh` builds the agent and runs its tests. They don't need a model.

`trials/run.sh` gives a model ten small tasks, and checks each result. Use it to compare models:

```sh
trials/run.sh results --address http://localhost:8181 --thinking-tokens 800
```
