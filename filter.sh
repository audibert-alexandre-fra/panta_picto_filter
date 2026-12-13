source .venv/bin/activate
cd src/panta_picto_filter/
python3 classification_group.py  gute_annotated_filtered.json
python3 classification_group.py  viki_annotated_filtered.json
python3 classification_group.py  wikihow_annotated_filtered.json