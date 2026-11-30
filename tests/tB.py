# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
import sys; sys.path.insert(0,'tests')
from keytest import *
go('nocan8m',[('run',300000),('shot','m_menu8.png'),('key','ENT'),('run',4000000),('key','S'),('key','SP'),('run',300000),('shot','m_pause8.png')])
go('128k',[('run',300000),('key','DN'),('key','DN'),('key','RT'),('key','ENT'),('run',8000000),('shot','m_128.png')])
