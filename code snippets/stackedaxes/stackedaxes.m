function [ax,xLine,xText] = stackedaxes(varargin)
% STACKEDAXES produces stacked plots similar to Matlab's stackedplot() but returns 
%   graphics handles allowing the user to modify the plot.
%
%   STACKEDAXES(X,Y), where X is a vector of length n and Y an n-by-m matrix, plots 
%   each column in y against X in a vertical stack of m axes, sharing the same x-axis.
%   X and Y can be numeric, duration, or datetime values.
%
%   STACKEDAXES(Y) plots each column in Y against its row indices.
%
%   STACKEDAXES(...,'DisplayLabels', L) specifies the ylabels for each axis where L is
%   a cell array of character vectors or a string array the same number of elements as 
%   the number of columns in Y.  
%
%   STACKEDAXES(..., NAME,VALUE) passes additional name-value pairs to the plot function.
%
%   STACKEDAXES(PARENT, ...) creates the stacked axes in the specified figure, panel, or
%   tab specified by PARENT. Otherwise the figure is created internally.
%
%   [AX,XLINE,XTEXT] = STACKEDAXES(...) returns handles to the axes, the vertical reference
%   line and the reference textbox that shows the current x-value.
%
%   Examples
%   ------------
%   x = 1:50;
%   y = rand(50,6);
%   stackedaxes(x,y)
%
%   load outdoors
%   stackedaxes(outdoors.Time,outdoors{:,1:3},'LineWidth',2)
%
%   See also stackedplot, annotation, plot

%   Copyright 2020 Adam Danz

% Version history
% vs 1.0.0 201119 first update to FEX

%% Input validation
narginchk(1,inf)
% Check if the first input argument is a figure handle
if isa(varargin{1},'matlab.graphics.Graphics')
    % stackedaxes(parent,___)
    parent = varargin{1};
    varargin = varargin(2:end);
else
    parent = [];
end
% Check that x and y are included and in expected format
if isempty(varargin)
    error(message('MATLAB:narginchk:notEnoughInputs'));
elseif numel(varargin)==1
    validateattributes(varargin{1},{'numeric','datetime','duration','logical','categorical'},{'2d'},mfilename,'y')
    y = varargin{1};
    x = ones(1,size(y,2));
else
    validateattributes(varargin{1},{'numeric','datetime','duration','logical'},{'vector'},mfilename,'x')
    validateattributes(varargin{2},{'numeric','datetime','duration','logical','categorical'},{'2d'},mfilename,'y')
    x = varargin{1};
    y = varargin{2};
    varargin = varargin(3:end);
    assert(numel(x)==size(y,1),'STACKEDAXES:XDataYDataMismatch','X must have length equal to the number of rows in Y')
end
nAxes = size(y,2); 
p = inputParser();
p.FunctionName = mfilename;
p.KeepUnmatched = true;	% pass unmatched to plot()
addOptional(p, 'DisplayLabels', [], @(x)validateattributes(x,{'cell','string'},{'numel',nAxes}))
parse(p,varargin{:})

if isempty(p.Results.DisplayLabels)
    displayLabels = strcat({'Column '},strtrim(cellstr(num2str((1:nAxes)'))));
else
    displayLabels = p.Results.DisplayLabels;
end

unmatchNameVal = reshape([fieldnames(p.Unmatched)'; struct2cell(p.Unmatched)'], 1, []);

%% Create figure, axes, and plots
if isempty(parent)
    parent = figure('Visible','off');
    % onCleanup deletes fig only if it's still invisible.
    cleanupObj = onCleanup(@()delete(parent(strcmpi(parent.Visible,'off'))));
end

% Compute axis positions (norm units)
frame = get(groot,'factoryAxesPosition');
axGap = 0.01; % inter-axes gap
axHeightWithGap = (frame(4)+axGap)/nAxes;
axPos = repmat([frame(1),0,frame(3),axHeightWithGap-axGap],nAxes,1);
axPos(:,2) = fliplr(frame(2):axHeightWithGap:sum(frame([2,4])));

ax = gobjects(nAxes,1);
for i = 1:nAxes
    ax(i) = axes('Units','Normalize','Position',axPos(i,:));
    plot(ax(i),x,y(:,i),unmatchNameVal{:})
    ylabel(ax(i),displayLabels{i})
    axis(ax(i),'tight')
    % Plot cosmetics similar to stackedplot()
    set(ax(i).YLabel,'Rotation',0,'HorizontalAlignment','Right','VerticalAlignment','middle')
    box(ax(i),'off')
    if i~=1 && ~verLessThan('Matlab','9.5')
        ax(i).Toolbar.Visible = 'off';
    end
    if i~=nAxes
        ax(i).XAxis.Visible = 'off';
    end
end

% Adjust for long y labels
outerPos = reshape([ax.OuterPosition],4,[])';
shift = max(max([outerPos(:,1);0.005])-outerPos(:,1));
axPos(:,1) = axPos(:,1)+shift; 
axPos(:,3) = axPos(:,3)-shift; 
set(ax,{'Position'},mat2cell(axPos,ones(nAxes,1),4))

% link x-axes
linkaxes(ax,'x')

%% Create mouse tracker line and text
% Get boundary of global axes in normalized coordinates
set(ax,'Units','Normalize')
axPos = reshape([ax.Position],4,[])';
globalAxBounds = [min(axPos(:,1:2)),max(sum(axPos(:,[1,3]),2)), max(sum(axPos(:,[2,4]),2))]; %[x0,y0,x1,y1]

% Create vertical ref line spanning axes and text that shows x-position
xLine = annotation(parent,'line',globalAxBounds([1,1]),globalAxBounds([2,4]),...
    'Color',[0,.6,1],'LineWidth',1.5,'HitTest','off','PickableParts','none','Visible','off');
xText = annotation(parent,'textbox',[globalAxBounds(3:4),.1,.1], 'FitBoxToText','on',...
    'VerticalAlignment','Bottom','HorizontalAlignment','Left','FontWeight','Bold','Color',xLine.Color,...
    'FontSize',10,'HitTest','off','PickableParts','none','Visible','off','String','',...
    'BackgroundColor',parent.Color,'LineStyle','none','Margin',1);

% Assign windowbuttonmotion fcn to figure
set(parent,'windowbuttonmotionfcn', {@xlineTrackerFcn, xLine, xText, ax(1)});

% Show figure
parent.Visible = 'on';

function xlineTrackerFcn(fig, ~, xLine, xText, ax)
% Responds to mouse movement in any of the axes and adjust the position
% of the vertical ref line and text that shows the x value.
underlyingAxes = ancestor(hittest(fig),'axes'); % undocumented
if isempty(underlyingAxes)
    % turn off ref line and text
    state = 'off';
else
    % Get mouse's position within figure in normalized coordinates
    % This requires that fig units are 'normalize'
    figUnits = fig.Units;
    fig.Units = 'Normalize';
    x = fig.CurrentPoint(1);
    fig.Units = figUnits;
    if x>=ax.Position(1) && x<=sum(ax.Position([1,3]))
        state = 'on';
        % Update ref line position
        xLine.X = [x,x];
        % Update text string and position
        if isa(underlyingAxes.XAxis,'matlab.graphics.axis.decorator.DatetimeRuler')
            xStr = datestr(num2ruler(underlyingAxes.CurrentPoint(1),underlyingAxes.XAxis)); 
        elseif isa(underlyingAxes.XAxis, 'matlab.graphics.axis.decorator.DurationRuler')  
            xStr = char(num2ruler(underlyingAxes.CurrentPoint(1),underlyingAxes.XAxis)); 
        else
            xStr = underlyingAxes.CurrentPoint(1); 
        end
        xText.String = xStr;
        xText.Position(1) = x;
    else
        state = 'off';
    end
end
% set visibility
xLine.Visible = state;
xText.Visible = state;
% drawnow('limitrate');  % not needed; I'll shelve-it for now.

