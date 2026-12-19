import re
from Npp import notepad, editor, LANGTYPE, NOTIFICATION

# gemini showed me how to do this, although I had to make modifications
# in particular:
# - FILEOPENED runs **before** the buffer is activated, so I have to fire on BUFFERACTIVATED.
#   how frustrating.

def check_shebang(args):
    #print('check_shebang(%s)' % repr(args))
    #print('getLangType() = %s' % notepad.getLangType())
    # Only run if the file currently has no syntax highlighting
    if notepad.getLangType() != LANGTYPE.TXT:
        return
    
    first_line = editor.getLine(0).strip()
    #print('first_line() = %s' % repr(first_line))
    if first_line.startswith('#!intcode'):
        notepad.runMenuCommand("Language", "Intcode")

#notepad.callback(check_shebang, [NOTIFICATION.BUFFERACTIVATED, NOTIFICATION.FILEOPENED])
notepad.callback(check_shebang, [NOTIFICATION.BUFFERACTIVATED])