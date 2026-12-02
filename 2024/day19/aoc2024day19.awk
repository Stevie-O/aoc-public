/,/ {
	split($0, patterns, ", ")
	pattern_count = NF
	next
}

$0 {
	# okay, so first, this entire loop is executing for *one* single design string.       
	# clean up after the previous word
	# NOTE: we do *not* clean up memo
    if ($0 in memo) {
        if (memo[$0] > 0) ++p1;
        p2 += memo[$0];
        next
    }

	delete queue_length
	delete queue
	# d = design ($0)
	d = $0
	dl = length($fw)
	queue[dl, ++queue_length[dl]] = d
	total_queued = 1
	while (total_queued > 0) {
		# find the shortest subword that we're working on
		for (wl = 1; wl <= dl; wl++) {
			ql = queue_length[wl]
			if (ql > 0) {
				qwe = queue[wl, ql]
                delete queue[wl, ql]
				--queue_length[wl]
				--total_queued
				break
			}
		}
		w = qwe
    #    print "dequeuing: " w " total_queued=" total_queued
		if (w == "") {
            print "this shouldn't have happened"
		} else if (w in memo) {
            print "cache hit! this also shouldn't have happened"
		} else {
			# schedule up recursive calls into w
            w_match_count = 0
            pending_count = 0
			for (i = 1; i <= pattern_count; i++) {
				wr = w	# w right
                #print "checking for pattern: " patterns[i]
				#if (sub("^" patterns[i], "", wr)) {
                if (substr(w, 1, length(patterns[i])) == patterns[i]) {
                    wr = substr(w, length(patterns[i])+1)
                    #print "splitting " w " into " patterns[i] " and " wr
					wrl = length(wr)	# wr length
                    if (wrl == 0) {
                        ++w_match_count
                        #print "word count for " w " is now " word_count[w]
                    } else if (wr in memo) {
                        w_match_count += memo[wr]
                        #print "word count for " wr " memoized as " memo[wr]
                        #print "word count for " w " is now " word_count[w]
                    } else {
                        pending_count++;
    					queue[wrl, ++queue_length[wrl]] = wr
		    			++total_queued
                    }
                }
            }
			if (pending_count > 0) {
                # requeue it for later
                wl = length(w)
                queue[wl, ++queue_length[wl]] = w
                ++total_queued
			} else {
                memo[w] = w_match_count
            }
		}
	}
	if (memo[d] > 0) {
		p1++
	}
	p2 += memo[d]

   # print "line " NR ": (" d ") -> p1=" p1 ", p2=" p2
}

END { print "Part 1: " p1 "\nPart 2: " p2 }
