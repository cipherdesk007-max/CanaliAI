# un posto solo e niente cache dei prompt in RAM: con due posti il 35B usciva dalla memoria e si rileggeva dal disco
exec /home/user/ggml-org/llama.cpp/build/bin/llama-server -m /home/user/work/maestro/q36.gguf --host 127.0.0.1 --port 8101 -np 1 -c 6656 -t 4 -tb 4 --jinja --no-webui --cache-ram 0 --ctx-checkpoints 3 "$@"
