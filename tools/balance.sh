#!/bin/zsh
# Pretend players of three skill levels play whole runs, without windows and faster than real time.
# Prints the wave each one dies in. Six runs side by side, one per performance core.
cd "${0:A:h:h}"
for skill in beginner decent expert; do
	for seed in 7 21; do
		tools/run.sh ${LIMIT:-100} --headless --fixed-fps 20 -- --window --preset=low --balance=$skill=$seed 2>&1 | grep -E "died|ALIVE|SCRIPT ERROR|KILLED" | sed "s/^/$skill $seed | /" &
	done
done
wait
