import plistlib,sys
tok=lambda t:{"Value":{"Type":t},"WFSerializationType":"WFTextTokenAttachment"}
A=[{"WFWorkflowActionIdentifier":"is.workflow.actions.openurl","WFWorkflowActionParameters":{"WFInput":tok("ExtensionInput"),"Show-WFInput":True}},
   {"WFWorkflowActionIdentifier":"is.workflow.actions.delay","WFWorkflowActionParameters":{"WFDelayTime":3}},
   {"WFWorkflowActionIdentifier":"is.workflow.actions.openurl","WFWorkflowActionParameters":{"WFInput":"yatra://back","Show-WFInput":True}}]
P={"WFWorkflowClientVersion":"3036.0.4.2","WFWorkflowMinimumClientVersion":900,"WFWorkflowMinimumClientVersionString":"900","WFWorkflowIcon":{"WFWorkflowIconStartColor":463140863,"WFWorkflowIconGlyphNumber":59446},"WFWorkflowTypes":[],"WFWorkflowInputContentItemClasses":["WFURLContentItem","WFStringContentItem"],"WFWorkflowOutputContentItemClasses":[],"WFWorkflowHasOutputFallback":False,"WFWorkflowImportQuestions":[],"WFWorkflowActions":A}
plistlib.dump(P,open(sys.argv[1],'wb'),fmt=plistlib.FMT_BINARY)
