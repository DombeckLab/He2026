%% README

% this script bins raw data table t in reference to camera trigger TTL signal
% binned data are saved in a table named data
% each file correspond to a single row in the table
% the script iterate through all the rows of table t

% Prerequisite: have a raw data table 't' saved as id_animal.mat

%% load file
id_animal = 'xx';
load(strcat(id_animal,'.mat'));



%% set constants
calib=0.6766*2;
%calib=0.4314;% Maite's treadmill calib factor
sf=2000; %remember to check sampling frequency
fps = 100; %final frequency after binning
fxn_f = 100; %switch frequency
dc = 0.5; %duty cycle of fxn gen
binsize = floor(sf/fps/10)*10; %bin size depends on the sampling frequency and the desired frequency



%% Process each row of the raw table and store the result in a new table called data

% check if there exist a binned data file already. If yes, load, if not,
% make new
binned_filename = strcat(id_animal,'_data.mat');

varNames = {'filename','id_animal','day'...
          'type_exp','length_stim','power_stim','type_stim'...
          'corrected470','corrected405','dff470', 'dff405', 'norm470','norm405'...
          'TTL','initiation','velocity','acceleration'};

varTypes = {'string','string', 'double'...
            'string','double','double', 'string'...
            'cell','cell','cell','cell','cell','cell'...
            'cell','cell','cell','cell'}; % Define variable types

if isfile(binned_filename)
    load(binned_filename)
else

    %create new table 'data' with the following columns and height of table 't'
    data = table('Size', [height(t), numel(varNames)], 'VariableTypes', varTypes, 'VariableNames', varNames);

end
%for every saved raw data file, bin it and save to binned data file

h = waitbar(0, 'Please wait...'); % Create the waitbar


for k = 1:height(t)
    waitbar(k/height(t), h, sprintf('Binning recording %d of %d', k, height(t)));
    %just calling the binning function for each row
    %return a single row binned table 

    if any(strcmp(data.filename, t.filename(k)))
        disp('Recording already binned. Skipping to the next one.')
        continue
    end

    binned = calib_binning_to_cam(t(k,:), binsize, calib, varNames, varTypes, fps);

    % assign the binned data to a row in the data table
    data(k,:) = binned;
    disp(k);
    
end
close(h); % Close the waitbar figure when done
% Save 
save(strcat(id_animal,'_data.mat'),'data');

%% Functions

function [binned] =  calib_binning_to_cam(unbinned, binsize, calib,varNames,varTypes,fps)
    % initiate a single row table 
    binned = table('Size', [1, numel(varNames)], 'VariableTypes', varTypes, 'VariableNames', varNames);

    %% load data into a table with some new columns we will use
    % raw data from unbinned table
    f520 = cell2mat(unbinned.sig520);
    fxn= cell2mat(unbinned.fxn); %function generator correspond to 470 TTL
    opto= cell2mat(unbinned.opto);
    initiation = cell2mat(unbinned.initiation);
    treadmill= cell2mat(unbinned.treadmill);
    cam_trigger = cell2mat(unbinned.camera);

    % new columns we will use later

    sample_size=length(f520);
    % wave generator indicator for the two wavelengths
    wave470 = zeros(1,sample_size)';
    wave405 = zeros(1,sample_size)';
    % indicator for wavelength change
    border = zeros(1,sample_size)';
    % columns to store the binned data later
    mean470 = NaN(1,sample_size)';
    mean405 = NaN(1,sample_size)';
    TTL = NaN(1,sample_size)';
    move_init = NaN(1,sample_size)';
    v = NaN(1,sample_size)';

    tloop = table(f520,fxn,treadmill,opto, initiation, wave470, wave405, border, mean470, mean405, TTL, move_init,v,cam_trigger);
    
    %% Find indicators for two different wavelengths to prepare for seperation

    %function generator on == 470; off == 405
    tloop.wave405(tloop.fxn<1)=1;
    tloop.wave470(tloop.fxn>1)=1;

    % find boarder data points when the function generator switches because we will discard it
    border405 = abs(diff(tloop.wave405));
    border470 = abs(diff(tloop.wave470));
    %pad the first datapoint so it has the same length
    border405 = [0 ; border405];
    border470(end+1)=1;
    %add two borders together to get the complete border cases
    tloop.border = border405+border470;
    
    %% Grab non-border data points and separate 470 from 405

    tloop.mean405(tloop.wave405==1 & tloop.border==0)=tloop.f520(tloop.wave405==1 & tloop.border==0);
    tloop.mean470(tloop.wave470==1 & tloop.border==0)=tloop.f520(tloop.wave470==1 & tloop.border==0);

    %% find the start of the first complete 470 cycle and discard timepoints before that

    i = 1;
    while (tloop.fxn(i)<1 || tloop.fxn(i+binsize/2-1)<1)
        i = i+1;
    end
    
    tloop = tloop(i:end,:);

    %% binning in reference to camera triggers (shoulde be set at 100fps)

    idx_cam_on = find(diff(tloop.cam_trigger > 2) == 1); 
    bin_idx = 0:1:binsize-1;

    %index of every bin with the rows being consecutive points
    chunk_idx = idx_cam_on + bin_idx;

    % WRITTEN IN CASE OF CAMERA NOT TURNED OFF BEFORE RECORDING
    % BECAUSE IM AN IDIOT AND I DO THAT SOMETIMES
    % make sure chunk index do not exceed array index
    max_cam_idx = max(chunk_idx(:));
    max_idx_allowed = length(tloop.mean470);

    while max_cam_idx > max_idx_allowed
        chunk_idx(end,:)=[];
        max_cam_idx = max(chunk_idx(:));
    end
    %% this is in case the camera is not on 

    if isempty(idx_cam_on)


    %% Bin each channel with bin size of 10 --> from 1000Hz to 100hz
        sig_470 = arrayfun(@(i) mean(tloop.mean470(i:i+binsize-1),'omitnan'),1:binsize:length(tloop.mean470)-binsize+1)';
        sig_405 = arrayfun(@(i) mean(tloop.mean405(i:i+binsize-1),'omitnan'),1:binsize:length(tloop.mean405)-binsize+1)';
        voltage = arrayfun(@(i) mean(tloop.treadmill(i:i+binsize-1),'omitnan'),1:binsize:length(tloop.treadmill)-binsize+1)';
        TTL = arrayfun(@(i) max(tloop.opto(i:i+binsize-1)),1:binsize:length(tloop.opto)-binsize+1)';
        TTL(isnan(TTL))=0;
        move_init = arrayfun(@(i) max(tloop.initiation(i:i+binsize-1)),1:binsize:length(tloop.initiation)-binsize+1)';
        move_init(isnan(move_init))=0;

    else
    % bin 470. 405 and velocity using the chunked index
        sig_470 = mean(tloop.mean470(chunk_idx),2,'omitnan');
        sig_405 = mean(tloop.mean405(chunk_idx),2,'omitnan');
        voltage = mean(tloop.treadmill(chunk_idx),2,'omitnan');

        % WHAT
        TTL_chunk = tloop.opto(chunk_idx)>0.1;
        TTL = any(TTL_chunk,2);

        init_chunk = tloop.initiation(chunk_idx)>0.1;
        move_init = any(init_chunk,2);
    
    end

    %% get calibrated velocity, acceleration, and get df/f

    % EXTRA step for initiation signals ==> debugging step in case the
    % initiation signal was on at the beginning of recording, which is fake
    if move_init(1)==1
        temp_index = find(move_init == 0, 1, "first");
        move_init(1:temp_index) = 0;
    end


    % We should probablty smooth velocity here huh
    voltage = voltage - 1.64;
    velocity= voltage*calib;
    smooth_vel = smoothdata(velocity,'movmedian',0.06*fps);
    acceleration = diff(smooth_vel).*fps;
    acceleration = [0; acceleration];

    % get baseline corrected fluorescnet traces
    [base_470, corrected_470] = baselineCorrect(sig_470);
    [base_405,corrected_405] = baselineCorrect(sig_405);
    
    % get % df/f
    dff470 = df_f(corrected_470);
    dff405 = df_f(corrected_405);
    
    % smoothed df/f
    smth_405 = smoothdata(dff405,'movmean',20);
    smth_470 = smoothdata(dff470,'movmean',20);

    % smoothed and normalized df/f
    norm_405 = normalize(smth_405,'center',0,'scale',max(smth_470));
    norm_470 =  normalize(smth_470,'center',0,'scale',max(smth_470));
    
    
    % put everything in the binned table to be returned
    binned.filename = unbinned.filename;
    binned.id_animal = unbinned.id_animal;
    binned.day = unbinned.day;

    binned.type_exp = unbinned.type_exp;
    binned.length_stim = unbinned.length_stim;
    binned.power_stim = unbinned.power_stim;
    binned.type_stim = unbinned.type_stim;


    binned.dff470 = {smth_470};
    binned.dff405 = {smth_405} ;
    binned.norm470 = {norm_470};
    binned.norm405 = {norm_405} ;
    binned.corrected470 = {corrected_470};
    binned.corrected405 = {corrected_405};
    binned.TTL = {TTL};
    binned.initiation = {move_init};
    binned.velocity = {velocity} ;
    binned.acceleration ={acceleration};

    %% nested function to substract 85% of the base (8th percentile of sliding window) first and divide by a new base (a new 8th percentile of sliding window)

    function [base_divide,corrected] = baselineCorrect(var)
        per = 8; %percentile for baseline
        sub = 0.85; % percentage to be subtracted
        win = 2001; %100Hz *20s
        %trying a larger window
        %win = 6001; %100Hz *60s

        % for each point, get all values in win around, sort them and get base = per
        len = size(var,1);
        original = var;
        if len==1
            original = original';
        end
        base_sub = zeros(len,1);
        base_divide = zeros(len,1);

        % sliding window for base to be substracted
        for idx = 1:len
            if idx<=floor(win/2)
                base_sub(idx)= prctile(original(idx:idx+win),per);
            elseif idx+floor(win/2)>len
                base_sub(idx) = prctile(original(idx-win:idx),per);
            else
                base_sub(idx) = prctile(original(idx-floor(win/2):idx+floor(win/2)),per);
            end
            %disp(idx);
        end
        subtracted = original-sub.*base_sub;
        % sliding window for base to be divided
        for idx = 1:len
            if idx<=floor(win/2)
                base_divide(idx)= prctile(subtracted(idx:idx+win),per);
            elseif idx+floor(win/2)>len
                base_divide(idx) = prctile(subtracted(idx-win:idx),per);
            else
                base_divide(idx) = prctile(subtracted(idx-floor(win/2):idx+floor(win/2)),per);
            end
            %disp(idx);
        end
        corrected = subtracted./base_divide;
    end

% get df/f with f0 = 8 percentile of var
    function [dff] =df_f(var)
        per = 8;
        base = prctile(var,per);
        dff = (var-base)./base.*100;

    end



end