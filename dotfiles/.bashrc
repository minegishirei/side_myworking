#!/usr/bin/env bash

_side_myworking_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
source "$_side_myworking_dir/.shellrc"
unset _side_myworking_dir