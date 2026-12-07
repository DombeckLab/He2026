function [idx]= StimIdx(ttl,f,min_delay)
 

    opto_sig=find(ttl>=0.25); %all TTL peaks
    
    %stupid way to find start of each stimulation train but it works for now
    i=1;
    idx=[];
    while i<length(opto_sig)
        current=opto_sig(i);%save current value of idx
        idx=[idx;current];
        [next,~]=find(opto_sig>(min_delay*f+current),1,'first');%find the next value that is at least 6000 points (6 seconds) after the current
        i=next; %start from there next iteration
    end
end