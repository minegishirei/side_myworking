#!/usr/bin/env zsh

_side_myworking_dir="${${(%):-%N}:A:h}"
source "$_side_myworking_dir/.shellrc"
unset _side_myworking_dir
