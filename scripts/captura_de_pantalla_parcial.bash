#!/bin/bash

grim -g "$(slurp)" - | swappy -f - -o ~/Imagenes/Capturas\ de\ pantalla/imagen_$(date +"%Y_%m_%d_%H_%M_%S").png
