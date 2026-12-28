#!/bin/sh
# Compila ed esegue le prove del pilota col compilatore Swift per Linux (Docker). Dalla cartella del progetto.
docker run --rm --network none -v "$PWD":/r:ro swift:6.1 sh -c 'mkdir /t && cp /r/CanaliAI/Agents/BrowserPilot.swift /r/CanaliAI/Agents/BrowserCompiti.swift /r/CanaliAI/Agents/Iniezioni.swift /t/ && cp /r/docs/progetti/browser-prove/pilot-main.swift /t/main.swift && cd /t && swiftc -swift-version 5 *.swift -o p && ./p'
