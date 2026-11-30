# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
import sys; sys.path.insert(0,'tests')
from keytest import *
go('disto2m',[('run',400000),('shot','m_menu.png'),
  ('key','DN'),('key','DN'),('key','RT'),  # passes = 1
  ('key','DN'),('key','RT'),          # stop after 1 error
  ('key','DN'),('key','DN'),('key','RT'),('key','RT'),  # first bank 2
  ('shot','m_menu2.png'),
  ('key','ENT'),('run',3000000),('key','S'),('run',200000),('shot','m_run.png'),
  ('run',60000000),('shot','m_stop.png'),('key','SP'),('run',60000000),('shot','m_done.png'),
  ], faults={0x120010:(0xFF,0x01)})
